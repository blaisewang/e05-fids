English | [中文](protocol.md)

# Departures board Bluetooth protocol v2

An open protocol without pairing or keys. Anything that can act as a BLE central can send: Windows, Linux, macOS, iPhone, Android, and browsers with Web Bluetooth. All integers are little endian.

> Any device nearby can change what the badge shows. Use it for public information only.

## Connection

The badge advertises the service `c2e6fd00-e966-1000-8000-bef9c223df6a` under the name `FIDS-XXXX`. Look for the service UUID. The name only tells several badges apart.

| Characteristic | Use |
|---|---|
| `c2e6fd01-…` | Notify: badge to host |
| `c2e6fd02-…` | Write without response: host to badge |

Subscribe to `fd01` first, then write to `fd02`. Only one host can be connected at a time. You may disconnect after sending, and the badge keeps showing the flights.

## Frames

`9E  sum  serial  cmd  length(u16)  data…`

`sum` is the low 8 bits of the sum of all bytes from `serial` to the end of `data`. A frame has at most 512 bytes and may be split into any number of writes to fit the MTU. `serial` can be anything. The badge does not check it.

| cmd | Data | Data in the reply |
|---|---|---|
| `10` HELLO | none | `[protocol version=2, most flights, features, characters u16]`. Bit 0 of the features means SETTINGS is supported, bit 1 means Chinese is, bit 2 means a stop on the way has a line of its own, bit 3 means the list shows city names of 6 or 7 Chinese characters. The last is the number of Chinese characters in the badge's font. 1.2.0 does not send it, so go by the length you receive |
| `20` BEGIN | `[total length u16]` | `[result]` |
| `21` DATA | `[offset u16, content…]`, strictly in order | none on success, `[result]` on an error |
| `22` COMMIT | `[CRC-32 u32]`, as in zlib, over the whole content | `[result]` |
| `30` DIAG | none | status data, see below |
| `40` REFRESH | sent by the badge when the user taps the title or has just lit the screen. Please send again | |
| `50` SETTINGS | `[brightness 1–100, volume 0–100]`, in percent | `[result]` |

Results: `0` success, `1` wrong length, `2` wrong order, `3` wrong checksum, `4` invalid content, `5` unknown command. The screen only changes when COMMIT returns `0`. Otherwise everything stays as it was.

SETTINGS are defaults, not a remote control. The badge applies a value only when it differs from the last one it received, and otherwise keeps what the user set on the badge. So you can send them on every connection. The brightness goes to the nearest of ten steps. Nothing is written to Flash: after a restart the values are 100% and 30% until new ones arrive. The badge ignores everything after the second byte, which is kept for later versions.

## Content

A header of 48 bytes, then 128 bytes for each flight, sorted by time. At most 30 flights, but go by the reply to HELLO, because the badge refuses the whole content if there are more. Text is printable ASCII, padded with `00`. For Chinese see below. Times are seconds since 2000-01-01 00:00 in the airport's local time, so the badge needs no time zone.

| Header offset | Type | Content |
|---|---|---|
| 0 | 2 bytes | `F1` |
| 2 | u8 | Format version `1` |
| 3 | u8 | Flags: 1 swaps touch X and Y, 2 flips X, 4 flips Y, 8 marks demo data. Bits 4–5 choose the button that lights the screen: 0 for the upper one, 1 to 3 as numbered at DIAG offset 42. Bit 6 for Chinese. Bit 7 is 0 |
| 4 | u32 | Current time, which sets the badge's clock |
| 8 | u16 | Seconds per page, at least 4 |
| 10 | u8 | Number of flights |
| 11 | u8 | Length of a flight, `128` |
| 12 | 4 characters | Airport code |
| 16 | 24 characters | Airport name shown below the title |
| 40 | u16 | Age of the data in seconds after which `STALE` appears |
| 42 | u16 | Seconds without use until the screen goes dark, at least 10. 0 for the default of 60, 65535 for never |
| 44 | u32 | Time the data was downloaded |

| Flight offset | Type | Content |
|---|---|---|
| 0 | u32 | Scheduled time |
| 4 | u32 | Estimated time, 0 if there is none |
| 8 | u8 | State: 0 on time, 1 estimated, 2 boarding soon, 3 boarding, 4 final call, 5 gate closed, 6 departed, 7 delayed, 8 cancelled |
| 9 | u8 | Reserved, 0 |
| 10 | 8 characters | Flight number |
| 18 | 4 characters | Destination code |
| 22 | 5 characters | Gate |
| 27 | 4 characters | Terminal |
| 31 | 8 characters | Check-in desk |
| 39 | 24 characters | Destination city |
| 63 | 24 characters | Airline |
| 87 | 24 characters | Stop on the way, 0 for a direct flight. Firmware without bit 2 of the HELLO features ignores it |
| 111 | 16 characters | Small print at the bottom, such as a codeshare number. If it starts with `DATA FROM `, the list shows it at the bottom too, for sources that have to be named |
| 127 | u8 | 0 |

### Chinese

With bit 6 of the flags set, the badge's own words are in Chinese, and five fields may hold Chinese characters in UTF-8: airport name, destination city, airline, stop and small print. All other fields remain ASCII.

- Only send this if bit 1 of the HELLO features is set. Older firmware refuses the whole content with result `4`.
- Characters from U+3000 to U+9FFF are allowed, 3 bytes each. Never cut one in half, or the whole content is refused.
- The badge only has the Chinese characters it needs, and how many depends on the firmware. In `daemon/Sources/FIDSCore/BadgeFont.swift`, `fontSteps` lists the characters that each firmware added. A later firmware has all of the earlier ones.
- Characters outside the font are not refused, but stay blank. Before sending, compare the number in the HELLO reply with the running total of `fontSteps`, and use only what the badge has. Firmware that sends no number has the first step only.
- City names may have up to 7 characters, or 5 if bit 3 of the HELLO features is not set. The list cuts off the rest. In the list, a destination without a Chinese name appears as its code.

## Status data

The reply to DIAG has 50 bytes, or 48 before 1.2.0. Later versions may add more at the end, so go by the length you receive.

| Offset | Type | Content |
|---|---|---|
| 0 | u32 | Milliseconds since the start |
| 4 | u32 | Number of complete contents received |
| 8 | 8 bytes | Touch readings for debugging |
| 16 | u8 | Touch interrupt line |
| 17 | u8 | Pin levels: bit 0 is PC10 (shared by both buttons, 0 when pressed), bit 1 is PC11 |
| 18 | u8 | Screen: 0 start, 1 list, 2 details |
| 19 | u8 | Number of flights |
| 24 | u16 | Battery voltage in mV |
| 26 | u8 | Battery percentage |
| 27 | u8 | 1 USB is supplying power, 2 charging, 4 full, 8 battery too low and charging first, 16 USB voltage detected, 32 trickle charging |
| 28 | u32 | Reasons for the last reset, one bit each as numbered in `RST_REASON` of the SDK |
| 32 | u16 | Charging current reading in mV. 1200 stands for 200 mA, or 20 mA while trickle charging |
| 34 | 2 bytes | State of the R2 long press reset in hardware, `33 22` when ready |
| 36 | u8 | State of the reset on USB changes in hardware |
| 37 | 2 bytes | Firmware version, major and minor. The third part is at offset 44 |
| 39 | u8 | ADC value of the last button press divided by 16. Near 0 for the upper button, about 42 for the lower one |
| 40 | u16 | ADC value of the button line, 0 to 4095. Near 4095 when nothing is pressed |
| 42 | u8 | Last button pressed: 0 none yet, 1 for 0 Ω, 2 for 1 kΩ, 3 for 2 kΩ |
| 43 | u8 | Screen: 1 lit, 0 dark |
| 44 | u8 | Third part of the firmware version |
| 45 | u8 | Current brightness in percent |
| 46 | u8 | Current volume in percent |
| 47 | u8 | Speaker: 0 not used since the start, 1 has played, 2 busy, 3 cannot be opened, 4 stopped responding while playing |
| 48 | u16 | Free memory in units of 16 bytes |

Reference code: the sender in `daemon/Sources/FIDSCore/Board.swift` and `daemon/Sources/e05-fids/Link.swift`, the receiver in `firmware/src/proto.c` and `firmware/src/board.c`.
