English | [中文](README.md)

# E05 airport departures board

Turns the E05 badge (360×360 round screen, JieLi BR35 / AC707N) into a split-flap airport departures board. The badge has Bluetooth but no Wi-Fi, so a device nearby downloads the flights and sends them over. A sender for the Mac is included. For other systems you can write your own with the [open protocol](docs/protocol.en.md).

<p align="center"><img src="docs/preview/en/board.gif" width="360" alt="Split-flap animation: the list of flights arrives, turns a page, then opens the details of one flight"></p>

| List | Boarding | Delayed |
|:---:|:---:|:---:|
| <img src="docs/preview/en/list.png" width="240" alt="Departures from Beijing Capital"> | <img src="docs/preview/en/detail.png" width="240" alt="Details of CA1501, boarding, leaves in 5 minutes"> | <img src="docs/preview/en/delayed.png" width="240" alt="Details of CA937, delayed to 13:55"> |
| **Volume** | **Charging** | **Power off** |
| <img src="docs/preview/en/volume.png" width="240" alt="Volume 30%"> | <img src="docs/preview/en/charging.png" width="240" alt="Charging, battery at 64%"> | <img src="docs/preview/en/power-off.png" width="240" alt="Asking whether to switch off"> |

The firmware's own drawing code made these pictures on a computer. They show Beijing Capital (PEK) with invented times, gates and states. The board can also be [switched to Chinese](docs/configuration.en.md#chinese), as shown in the [Chinese README](README.md).

> **This is a personal project and has nothing to do with the maker of the badge.** Flashing firmware can leave a badge unusable. You do it at your own risk.

> **There are no firmware packages here.** They would contain third-party code that cannot be freely distributed, so you have to [build your own](docs/building.en.md).

## Features

- A split-flap list of up to 30 flights on 5 pages. Tap a row for the gate, terminal, check-in desk, state and a countdown.
- Almost any airport, with data from AeroDataBox or a program of your own. Some airports have free public data and need no key, see [Configuration](docs/configuration.en.md#airports-without-a-key).
- English and Chinese, switched with one command.
- Keeps showing flights when the sender is gone, and removes those that have left by its own clock.
- Flap sounds, brightness, volume, automatic screen off, power off and charging.

## Getting started

**1. Flash the firmware.** Build and flash it as described in [docs/building.en.md](docs/building.en.md). After the restart the badge shows `WAITING FOR FLIGHT DATA`.

**2. Install the Mac sender.** It needs macOS 13 or later and the Xcode command line tools.

```sh
daemon/fids install       # build, install to ~/Applications and start at every login
```

macOS asks for permission to use Bluetooth. The badge cannot connect until you allow it. macOS may ask again after you reinstall.

**3. Choose the flights.** The default is Beijing Capital from AeroDataBox, which needs [a key](docs/configuration.en.md#aerodatabox-keys). Without a key you get Hong Kong airport, with nothing to set up, or [another airport without a key](docs/configuration.en.md#airports-without-a-key).

| Command | What it does |
|---|---|
| `daemon/fids status` | Shows the connection and the latest log lines |
| `daemon/fids config` | Edits the configuration. Run `refresh` afterwards to apply it |
| `daemon/fids refresh` | Rereads the configuration and downloads now |
| `daemon/fids language zh` | Switches to Chinese, `en` switches back. Takes effect at once and uses no quota |
| `daemon/fids show` | Prints the flights in the terminal, without Bluetooth |
| `daemon/fids forget` | Lets you use another badge |
| `daemon/fids diag` | Shows touch and button readings for 30 seconds |
| `daemon/fids uninstall` | Stops and removes the sender, keeps the configuration |

## Documentation

| Document | Contents |
|---|---|
| [Using the badge](docs/usage.en.md) | Touch, buttons, switching on and off, sound and battery |
| [Configuration](docs/configuration.en.md) | All settings, Chinese, keys and quota, other airports |
| [Building the firmware](docs/building.en.md) | Tests, building, flashing, fonts and preview pictures |
| [Bluetooth protocol](docs/protocol.en.md) | For writing your own sender |
| [Changelog](CHANGELOG.md) | What changed in each version, in Chinese |

The source has two parts: `firmware/` is the badge firmware with tests that run on a computer, and `daemon/` is the Mac sender, written in Swift.

## Security

Anyone can write to the badge over Bluetooth. There is no pairing and no key, so any device nearby can change what it shows. Use it for public information only.

## License

Our own code and documentation are under the [MIT License](LICENSE). Third-party content is not covered:

- The fonts, Barlow Condensed and Noto Sans SC, are under the SIL Open Font License 1.1.
- Some files come from E05 Rescue Assistant and are for noncommercial use only (PolyForm Noncommercial 1.0.0). The firmware as a whole therefore cannot be used commercially.
- The screen setup data in `firmware/src/lcd_jd9855_init.inc` was extracted from the original E05 firmware and comes with no license.

[THIRD_PARTY.md](THIRD_PARTY.md) lists every file, in Chinese.
