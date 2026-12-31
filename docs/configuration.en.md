English | [中文](configuration.md)

# Configuration

The file is `~/.config/e05-fids/config.json`. Missing settings use their default. Edit it with `daemon/fids config`, then run `daemon/fids refresh` to apply it.

| Setting | Default | Meaning |
|---|---|---|
| `provider` | `"aerodatabox"` | `aerodatabox` for almost any airport (needs a key), `hkg` and the other [airports without a key](#airports-without-a-key), `command` for your own program, `demo` for a demonstration |
| `airport` | `"PEK"` | The airport for `aerodatabox`, as a three-letter code |
| `fallback` | `"hkg"` | The provider to use when `aerodatabox` has no quota left. Empty keeps the last flights |
| `refreshSeconds` | `1800` | Time between downloads, at least 30. In between, the sender tops up the badge every 5 minutes from what it already has, which uses no quota |
| `refreshByProvider` | See [below](#airports-without-a-key) | A separate time between downloads for single providers, at least 30, for example `{"hkg": 120}`. The ones you leave out keep their default, or use `refreshSeconds` if they have none. It also applies while a provider stands in as `fallback` |
| `pageSeconds` | `12` | How long each page stays |
| `maxFlights` | `30` | A page holds 6 flights, so 30 are 5 pages. The firmware takes no more |
| `hoursAhead` | `6` | Only shows flights within this many hours, 1 to 24. There are fewer pages at night. With no flights at all it shows the next 6 |
| `airlines` | `[]` | Only these airlines, such as `["CX", "SQ"]` |
| `airports` | `[]` | Only flights to these airports, such as `["SIN", "SFO"]` |
| `badge` | `""` | Chooses a badge by its Bluetooth name, such as `"FIDS-1A2B"`. Empty stays with the first badge that took a board |
| `command` | `[]` | The program and its arguments when `provider` is `command` |
| `touch` | all `false` | `swapXY`, `flipX` and `flipY`, for a badge whose touch directions are wrong |
| `screenSeconds` | `60` | Seconds without use until the screen goes dark, 10 to 3600. `0` keeps it on |
| `brightness` | `100` | Default brightness, 5 to 100. The badge takes the nearest step. It only overrides what you set on the badge when you change it here. The badge also returns to it after a restart |
| `volume` | `30` | Default volume, 0 to 100, where 0 is silent. Like `brightness`, it only overrides the badge when you change it here |
| `language` | `"en"` | Language of the board, `"en"` or `"zh"`. `fids language` is the easiest way to change it |
| `screenKey` | `0` | The button that lights the screen, `0` for the upper one. If your buttons are swapped, run `fids diag`, press the button you want and enter the `lastKey` it shows |

## Chinese

Run `daemon/fids language zh` for Chinese and `en` for English. It takes effect at once. The sender translates by airport and airline code before it sends the board. The names are in `daemon/Sources/FIDSCore/Chinese.swift`.

- It needs firmware 1.2.0 or later. An older badge stays in English, and the log says so.
- The Chinese list has no gate column, to leave room for the destination. The gate is in the details.
- A destination without a Chinese name appears as its three-letter code in the list and in English in the details.
- When an older firmware lacks a character, the names that need it are sent in English. The others stay in Chinese.
- The badge does not store the language. After a restart it is in English until the first board arrives.

The badge only holds the characters it needs. After adding names, [generate the font again](building.en.md#fonts-and-preview-pictures) and rebuild the firmware.

## AeroDataBox keys

Subscribe to [AeroDataBox](https://rapid.aerodatabox.com/pricing) on RapidAPI and put the key into `~/.rapidapi/`, one file per key, with any name and mode 600. Files that other users can read are skipped. Added or removed keys count from the next download, without a restart.

- Each download uses one key, the one with the most calls left, so that all keys wear evenly. If a key is refused or used up, the next one takes over at once.
- When all are used up, `fallback` takes over until the quota resets. The number of calls left comes from the server's response headers. It is kept by file name in `~/.config/e05-fids/quota.json`, never with the key itself. `source` and `note` in `fids status` show the current state.
- Nothing is downloaded while the badge is not connected or its screen is dark. If the interval has passed when you light the screen, the sender downloads at once and the new flights show within seconds. While the screen is dark, the badge is still topped up from what was already downloaded.
- Tapping the title on the badge does not download before the interval has passed. `fids refresh` and `fids show` use one download each.
- A download costs 2 units. One every 30 minutes, all day long, makes 2,880 units a month:

| RapidAPI plan (as of December 2026) | Units a month | Lasts |
|---|---|---|
| Basic, free | 400 | About 4 days |
| Pro, $8 | 5,000 | All month |
| Ultra, $40 | 50,000 | All month |

Section 6.1.6 of the AeroDataBox [terms](https://aerodatabox.com/terms) forbids using several accounts or keys to get more free quota. The free plan also requires you to name the source, so flights without a codeshare number show `DATA AERODATABOX` at the bottom of their details.

## Airports without a key

| `provider` | Airport | Default time between downloads, in seconds | Not in the data |
|---|---|---|---|
| `hkg` | Hong Kong | 300 | |
| `tpe` | Taipei Taoyuan | 300 | Boarding states |
| `hnd` | Tokyo Haneda | 600 | Counters and next-day flights of domestic routes |
| `nrt` | Tokyo Narita | 300 | Stops on the way, gates for the next day |
| `dxb` | Dubai International | 600 | Counters |
| `osl` | Oslo | 300 | Terminals, codeshare numbers, boarding states |

They cost no quota. Change the time with `refreshByProvider`. Haneda and Dubai send large files, so they are asked less often.

Oslo uses the open data of the Norwegian airport operator: [Flight data from Avinor](https://www.avinor.no). Its [terms](https://partner.avinor.no/en/services/flight-data/) require the source to be named next to the flights, so the list and the details show `DATA FROM AVINOR` at the bottom, and `fids status` has the full line with the address.

The others use the public data of the airports' own websites. These are not official interfaces, and their format may change. The websites of Haneda and Narita only mention personal use as allowed ([Haneda](https://tokyo-haneda.com/en/site_policy), [Narita](https://www.narita-airport.jp/zh-tc/copyright/)). Read the terms of each airport before you show its flights in public or commercially.

## Other airports

Write a program that prints the JSON below, then set `"provider": "command", "command": ["/path/to/script"]`:

```json
{"airport": "SIN", "name": "Singapore", "timezone": "Asia/Singapore", "flights": [
  {"scheduled": "2026-12-29T20:15:00+08:00", "estimated": "2026-12-29T20:40:00+08:00",
   "number": "SQ12", "place": "LAX", "city": "Los Angeles", "airline": "Singapore Airlines",
   "gate": "A1", "terminal": "T3", "desk": "5", "status": "delayed", "via": "NRT", "footnote": "NH7012"}]}
```

`scheduled`, `number` and `place` are required. `via` is a stop on the way, a three-letter code or a name. `status` is one of `scheduled`, `estimated`, `boarding soon`, `boarding`, `final call`, `gate closed`, `departed`, `delayed` and `cancelled`.
