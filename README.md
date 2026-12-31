[English](README.en.md) | 中文

# E05 机场航班屏

把 E05 徽章（360×360 圆屏，杰理 BR35 / AC707N）变成翻牌式的机场出发航班屏。徽章只有蓝牙，没有 Wi-Fi，航班由附近的设备下载后推送过来。这里附带 Mac 上的发送端，其他系统可以按[公开的协议](docs/protocol.md)自己写。

<p align="center"><img src="docs/preview/zh/board.gif" width="360" alt="翻牌动画：航班列表刷新、翻页，再打开一个航班的详情"></p>

| 列表 | 登机中 | 延误 |
|:---:|:---:|:---:|
| <img src="docs/preview/zh/list.png" width="240" alt="北京首都机场的出发航班列表"> | <img src="docs/preview/zh/detail.png" width="240" alt="CA1501 详情，5 分钟后起飞，正在登机"> | <img src="docs/preview/zh/delayed.png" width="240" alt="CA937 详情，延误到 13:55"> |
| **音量** | **充电** | **关机** |
| <img src="docs/preview/zh/volume.png" width="240" alt="音量 30%"> | <img src="docs/preview/zh/charging.png" width="240" alt="正在充电，电量 64%"> | <img src="docs/preview/zh/power-off.png" width="240" alt="关机确认画面"> |

以上画面由固件的绘图代码在电脑上生成，以北京首都机场（PEK）为例，航班时刻、登机口和状态是虚构的。界面默认是英文，可以[切换成中文](docs/configuration.md#中文界面)，英文界面见 [English README](README.en.md)。

> **这是个人项目，与徽章厂商无关。** 刷写固件可能让徽章无法使用，请自行承担风险。

> **仓库不提供编译好的固件包。** 其中含有不能随意分发的第三方内容，需要[自行构建](docs/building.md)。

## 功能

- 翻牌式航班列表，最多 5 页、30 班，点一行看详情：登机口、航站楼、值机区、状态和倒计时。
- 任意机场，数据来自 AeroDataBox 或自己的程序。部分机场有免费的公开数据，不需要密钥，见[配置说明](docs/configuration.md#不需要密钥的机场)。
- 中文和英文界面，一条命令切换。
- 发送端断开时继续显示，并按自己的时钟移除已起飞的航班。
- 翻牌声、亮度、音量、自动熄屏、关机和充电。

## 开始使用

**1. 刷写固件。** 按 [docs/building.md](docs/building.md) 构建并刷写。徽章重启后显示 `WAITING FOR FLIGHT DATA`。

**2. 安装 Mac 发送端。** 需要 macOS 13 或更高版本，以及 Xcode 命令行工具。

```sh
daemon/fids install       # 编译、安装到 ~/Applications，登录时自动启动
daemon/fids language zh   # 换成中文界面
```

macOS 会询问蓝牙权限，允许之后才能连上徽章。重新安装后可能会再问一次。

**3. 选择数据源。** 默认用 AeroDataBox 显示北京首都机场，需要[放入密钥](docs/configuration.md#aerodatabox-密钥)。没有密钥时显示香港机场，不用任何设置，也可以换成[其他不需要密钥的机场](docs/configuration.md#不需要密钥的机场)。

| 命令 | 作用 |
|---|---|
| `daemon/fids status` | 连接状态和最近日志 |
| `daemon/fids config` | 编辑配置，保存后运行 `refresh` 生效 |
| `daemon/fids refresh` | 重新读配置并立刻下载 |
| `daemon/fids language zh` | 换成中文，`en` 换回英文。马上生效，不消耗额度 |
| `daemon/fids show` | 只在终端显示航班表，不用蓝牙 |
| `daemon/fids forget` | 换一台徽章 |
| `daemon/fids diag` | 30 秒触摸和按键读数 |
| `daemon/fids uninstall` | 停止并删除，保留配置 |

## 文档

| 文档 | 内容 |
|---|---|
| [操作说明](docs/usage.md) | 触摸、按键、开关机、声音和电池 |
| [配置](docs/configuration.md) | 所有配置项、中文界面、密钥和额度、接入其他机场 |
| [构建固件](docs/building.md) | 测试、构建、刷写，生成字库和预览图 |
| [蓝牙协议](docs/protocol.md) | 自己写发送端时看这里 |
| [更新记录](CHANGELOG.md) | 各版本的变化 |

源码分两部分：`firmware/` 是徽章固件和它在电脑上运行的测试，`daemon/` 是用 Swift 写的 Mac 发送端。

## 安全

蓝牙写入是开放的，没有配对和密钥，附近的任何设备都能改写屏幕内容。只用它显示公开信息。

## 许可

自己的代码和文档使用 [MIT 许可证](LICENSE)。字体、屏幕驱动等第三方内容不在此范围内，见 [THIRD_PARTY.md](THIRD_PARTY.md)。其中来自 E05 Rescue Assistant 的几个文件只允许非商业使用，所以整个固件也不能商用。
