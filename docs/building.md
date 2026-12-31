[English](building.en.md) | 中文

# 构建固件

## 测试

不依赖徽章、SDK 或 Docker，装好 Xcode 命令行工具就能运行：

```sh
firmware/test.sh                                  # 固件的协议、界面、电量、喇叭和关机流程
swift run --package-path daemon fids-check        # Mac 端，以及它和固件之间的互通
```

## 构建和封装

还需要以下内容，都不在本仓库里：

| 内容 | 默认位置 | 环境变量 |
|---|---|---|
| E05 的板级补丁和封装工具，来自 [E05 Rescue Assistant](https://github.com/Binarytree200/E05-Private-DevKit)，用 `v1.2.5` 测试过 | 与本仓库同级的 `e05-rescue-assistant` | `E05_REFERENCE` |
| 杰理 AC707N SDK，[`e_badge_707_sdk_200`](https://github.com/GizClaw/e_badge_707_sdk_200)，提交 `d0167685` | `~/e05-deps/e_badge_707_sdk_200` | `E05_SDK` |
| 杰理 Linux pi32v2 工具链，需自行合法取得 | `~/e05-deps/jieli-linux-toolchains-20260730.1` | `E05_TOOLCHAIN` |
| Docker 镜像 | `e05-builder:local` | `E05_BUILD_IMAGE` |

```sh
git clone -b v1.2.5 https://github.com/Binarytree200/E05-Private-DevKit.git ../e05-rescue-assistant
docker build --platform linux/amd64 -t e05-builder:local firmware   # 只需一次
firmware/build.sh                                                   # 干净构建，输出 FIDS_RUN
python3 firmware/package.py <FIDS_RUN>                              # 封装并离线预检，输出到 firmware/out/
```

封装需要助手 1.2.5 在本机留下的徽章备份，默认用最近一次更新前的那份。刚装好 R2、还没更新过时，用 `--reference` 指定安装时留下的 `after.bin`。镜像里包含你那台徽章的数据，只给它自己用，不要分享。

## 刷写

使用 [E05 Rescue Assistant](https://github.com/Binarytree200/E05-Private-DevKit) 1.2.5，在它的[发布页](https://github.com/Binarytree200/E05-Private-DevKit/releases/tag/v1.2.5)下载。安装 R2、更新应用和恢复备份的步骤见它的说明。

> **固件包只适用于已装 R2 的 E05，禁止用其他工具整片写入。** 助手只更新应用区，保留徽章自己的数据。固件包也不能当作备份，刷写前请先备份徽章。

## 字库和预览图

增加译名，或改动固件里的中文后，如果用到了字库里没有的字，要重新生成汉字字库。新字按 `firmware/src/version.h` 里的版本号记录，请先改版本号。字体用 Google Fonts 上的 [Noto Sans SC](https://github.com/google/fonts/tree/main/ofl/notosanssc) 可变字体版本：

```sh
pip install fonttools
python3 firmware/tools/make_han.py NotoSansSC.ttf
```

它同时更新固件的 `han.inc` 和发送端的 `BadgeFont.swift`，所以两边要一起重新构建。

改动界面后，重新生成 `docs/preview/` 里的中英文预览图：

```sh
pip install pillow
python3 firmware/tools/make_preview.py
```
