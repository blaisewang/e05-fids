English | [中文](building.md)

# Building the firmware

## Tests

They need no badge, SDK or Docker, only the Xcode command line tools:

```sh
firmware/test.sh                                  # protocol, screens, battery, speaker and power-off of the firmware
swift run --package-path daemon fids-check        # the Mac sender, and how it works with the firmware
```

## Building and packaging

You also need the following, none of which is in this repository:

| What | Default location | Environment variable |
|---|---|---|
| Board patch and packaging tools of the E05, from [E05 Rescue Assistant](https://github.com/Binarytree200/E05-Private-DevKit), tested with `v1.2.5` | `e05-rescue-assistant` next to this repository | `E05_REFERENCE` |
| JieLi AC707N SDK, [`e_badge_707_sdk_200`](https://github.com/GizClaw/e_badge_707_sdk_200), commit `d0167685` | `~/e05-deps/e_badge_707_sdk_200` | `E05_SDK` |
| JieLi pi32v2 toolchain for Linux, which you have to obtain lawfully yourself | `~/e05-deps/jieli-linux-toolchains-20260730.1` | `E05_TOOLCHAIN` |
| Docker image | `e05-builder:local` | `E05_BUILD_IMAGE` |

```sh
git clone -b v1.2.5 https://github.com/Binarytree200/E05-Private-DevKit.git ../e05-rescue-assistant
docker build --platform linux/amd64 -t e05-builder:local firmware   # only once
firmware/build.sh                                                   # clean build, prints FIDS_RUN
python3 firmware/package.py <FIDS_RUN>                              # packages and checks offline, writes to firmware/out/
```

Packaging needs a backup of your badge that assistant 1.2.5 left on this Mac. It takes the one from before the latest update. If you have just installed R2 and never updated, pass the `after.bin` of that installation with `--reference`. The image contains data of your badge. Use it only for that badge and do not share it.

## Flashing

Use [E05 Rescue Assistant](https://github.com/Binarytree200/E05-Private-DevKit) 1.2.5 from its [release page](https://github.com/Binarytree200/E05-Private-DevKit/releases/tag/v1.2.5). Its documentation explains how to install R2, update the application and restore a backup.

> **The package is only for an E05 with R2 installed. Never write it as a whole with another tool.** The assistant updates only the application area and keeps the badge's own data. The package is not a backup either, so back up your badge before you flash it.

## Fonts and preview pictures

If added names, or changed Chinese words in the firmware, need characters that the font lacks, generate the Chinese font again. New characters are recorded under the version in `firmware/src/version.h`, so raise that first. Use the variable version of [Noto Sans SC](https://github.com/google/fonts/tree/main/ofl/notosanssc) from Google Fonts:

```sh
pip install fonttools
python3 firmware/tools/make_han.py NotoSansSC.ttf
```

This updates both `han.inc` in the firmware and `BadgeFont.swift` in the sender, so rebuild both.

After changing a screen, generate the pictures in `docs/preview/` again, for both languages:

```sh
pip install pillow
python3 firmware/tools/make_preview.py
```
