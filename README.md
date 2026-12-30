# E05 机场航班屏

把 E05 徽章（360×360 圆屏，杰理 BR35 / AC707N）变成翻牌式的机场出发航班屏。数据由附近的设备通过蓝牙推送，这里附带 Mac 上的 daemon。协议是公开的，见 [docs/protocol.md](docs/protocol.md)，其他系统也可以写自己的发送端。

<p align="center"><img src="docs/preview/board.gif" width="360" alt="翻牌动画：航班列表刷新、翻页，再打开一个航班的详情"></p>

| 列表 | 登机中 | 延误 |
|:---:|:---:|:---:|
| <img src="docs/preview/list.png" width="240" alt="北京首都机场的出发航班列表"> | <img src="docs/preview/detail.png" width="240" alt="CA1501 详情，5 分钟后起飞，正在登机"> | <img src="docs/preview/delayed.png" width="240" alt="CA937 详情，延误到 13:55"> |
| **音量** | **充电** | **关机** |
| <img src="docs/preview/volume.png" width="240" alt="音量 30%"> | <img src="docs/preview/charging.png" width="240" alt="正在充电，电量 64%"> | <img src="docs/preview/power-off.png" width="240" alt="关机确认画面"> |

以上画面由固件的绘图代码在电脑上生成，以北京首都机场（PEK）为例，航班时刻、登机口和状态是虚构的。

> **这是个人项目，与徽章厂商无关。** 刷写固件可能让徽章无法使用，请自行承担风险。

> **仓库不提供编译好的固件包。** 其中含有不能随意分发的第三方内容。[自行构建](#构建固件)需要另外准备 SDK、工具链和板级补丁。

| 目录 | 内容 |
|---|---|
| `firmware/` | 徽章固件：界面、蓝牙协议、充电保护、喇叭，以及在电脑上运行的测试 |
| `daemon/` | Mac 发送端，Swift 编写，macOS 13 或更高版本 |
| `docs/` | [蓝牙协议](docs/protocol.md)、翻牌声试听 `flaps.wav` |
| `CHANGELOG.md` | [更新记录](CHANGELOG.md) |

## 为什么需要 daemon

徽章只有蓝牙，没有 Wi-Fi，自己下载不了航班数据，需要一台联网设备转发。

更新失败或发送端断开时，徽章继续显示上次的内容，并用自己的时钟移除已经起飞的航班。数据过旧时底部显示红色 `STALE`，此时至少保留最后一页，不会变成空白。徽章断电或重启后，内容会清空，等下一次推送。

## 操作

| 操作 | 列表 | 详情 |
|---|---|---|
| 点一行 | 打开该航班 | 返回列表 |
| 点标题区 | 请发送端立刻刷新 | 返回列表 |
| 点时钟区 | 下一页 | 返回列表 |
| 左右滑 | 翻页 | 上一个 / 下一个航班 |
| 上下滑 | 翻页 | 返回列表 |
| 上键按一下 | 点亮屏幕，60 秒无操作后自动熄灭；亮着时按一下立即熄灭 | 同左 |
| 上键按住 | 逐档变亮，共十档：5、10、15、20、30、40、50、60、80、100% | 同左 |
| 上键按住约 3.5 秒 | 询问是否关机，见下文 | 同左 |
| 上键连按两下 | 保持常亮，再连按两下恢复自动熄屏 | 同左 |
| 下键短按 | 下一页 | 下一个航班 |
| 下键按住 | 逐档变暗，到 5% 为止 | 同左 |
| 手指按住屏幕约半秒 | 打开音量，见下文 | 同左 |
| 下键按住 12 秒后松开 | 插着 USB 时进入救援模式，没插时重启 | 同左 |

列表每 12 秒自动翻页，详情 30 秒无操作后返回。详情外圈是一小时倒计时。列表右侧的弧线是页码，一段代表一页。页数随航班数变化，1 到 5 页，每页 6 班。

熄屏后蓝牙和充电照常，新航班继续接收。按任一键点亮，列表从第一页开始。触摸不会点亮，避免误触；亮着时触摸或按键会重新计时。常亮只到按键熄屏或重启为止，没插电且电量不高于 10% 时暂停。

两个键接在同一根线上，所以上键长按 8 秒以上同样会触发复位。

## 开机和关机

- **关机：** 按住上键约 3.5 秒，亮度升到头以后再等半秒，出现 `POWER OFF` 画面时松开。点 `SWITCH OFF` 或再按一下上键确认，点别处、按下键或 8 秒不操作则取消，亮度恢复成按住之前的值。熄屏时也可以直接按住。
- **开机：** 按一下任意一个键，或插上 USB。
- 画面变黑后还要约 3 秒才真正断电，这期间按键没有反应。关机后航班内容会清空，开机连上发送端后重新显示。
- 插着 USB 时不能关机，画面会提示先拔线。
- 按住不要超过 8 秒，那是硬件复位，徽章会重启。
- 电量耗尽时的自动关机只能用 USB 开机，按键无效，免得反复启动把电池耗得更低。

## 声音

只有你操作时才响：翻页、打开和关闭详情、切换航班、点亮屏幕时，喇叭会随着叶片落下发出翻牌声。列表自动翻页、详情自动返回、时钟跳动、航班数据更新和充电画面都没有声音。声音是程序合成的，不是录音，见 `firmware/tools/make_clicks.py`。

手指按住屏幕任意位置约半秒，会打开音量画面，默认 30%：

- 手指不松开，直接上滑变大、下滑变小，每格 10%。松开后再滑也可以。
- 画面打开时，上键变大，下键变小。画面关闭后，两个键恢复原来的功能，所以和亮度调节不冲突。
- 每变一格都会用新音量响一下。调到 0 是静音，喇叭不会通电。
- 点一下关闭，或者停手 3 秒后自动关闭。

## 电池

底部弧线是电量，20% 以下变黄，10% 以下变红，USB 供电时数字旁出现闪电。插上 USB 会全屏显示几秒充电圆环，点一下可以立刻关掉。

- 百分比由电压换算，充电和放电各用一条曲线，取自原厂固件。刚开机或插拔 USB 后的第一分钟不准，之后充电时只升、放电时只降。充满前最多显示 99%。
- 开着也能充电，参数与原厂一致（200 mA，电量极低时 20 mA），截止电压取 4.20 V，比原厂低 0.02 V。
- 没插 USB 时，电压降到 3.5 V 会自动关机，插上 USB 会自动开机。
- 电量过低时插上 USB，充电圆环和 `LOW BATTERY` 只亮 10 秒，免得背光耗掉充进去的电，按任一键可以再看。充到 3.6 V 后自动进入正常画面。
- 长期摆放并保持常亮时，请插着 USB。

## 使用

```sh
daemon/fids install     # 编译、安装到 ~/Applications，登录时自动启动
daemon/fids status      # 连接状态和最近日志
daemon/fids config      # 编辑配置，保存后运行 refresh 生效
daemon/fids refresh     # 重新读配置并立刻下载
daemon/fids show        # 只在终端显示航班表，不用蓝牙
daemon/fids forget      # 换一台徽章
daemon/fids diag        # 30 秒触摸和按键读数
daemon/fids uninstall   # 停止并删除，保留配置
```

首次运行时 macOS 会询问蓝牙权限。重新编译安装后可能会再问一次。

## 配置

`~/.config/e05-fids/config.json`，缺少的字段使用默认值：

| 字段 | 默认 | 说明 |
|---|---|---|
| `provider` | `"aerodatabox"` | `aerodatabox` 任意机场（要密钥）、`hkg` 香港、`tpe` 桃园、`command` 自定义、`demo` 演示 |
| `airport` | `"PEK"` | `aerodatabox` 显示的机场，三字码 |
| `fallback` | `"hkg"` | `aerodatabox` 没有可用额度时换成哪个数据源，留空则保留上次的航班 |
| `refreshSeconds` | `1800` | 下载间隔，最小 30。两次下载之间，daemon 每 5 分钟用已下载的航班补满徽章，不消耗额度 |
| `pageSeconds` | `12` | 每页停留时间 |
| `maxFlights` | `30` | 每页 6 班，30 班是 5 页，也是固件上限 |
| `hoursAhead` | `6` | 只显示几小时内的航班，1 到 24。深夜航班少时页数随之减少；一班都没有时显示接下来的 6 班 |
| `airlines` | `[]` | 只看这些航司，如 `["CX", "SQ"]` |
| `airports` | `[]` | 只看飞往这些机场的航班，如 `["SIN", "SFO"]` |
| `badge` | `""` | 按蓝牙名指定徽章，如 `"FIDS-1A2B"`。留空时固定使用第一次成功送达的那台 |
| `command` | `[]` | `provider` 为 `command` 时运行的程序和参数 |
| `touch` | 全 `false` | `swapXY`、`flipX`、`flipY`，触摸方向不对时调整 |
| `screenSeconds` | `60` | 没有操作多少秒后熄屏，10 到 3600，`0` 为一直亮着 |
| `brightness` | `100` | 默认亮度，5 到 100，徽章取最接近的一档。改动后才会覆盖徽章上调的亮度，徽章重启后也回到这里 |
| `volume` | `30` | 默认音量，0 到 100，0 为静音。和 `brightness` 一样，改动后才会覆盖徽章上调的音量 |
| `screenKey` | `0` | 哪个键控制亮灭屏，`0` 为上键。如果上下键反了，运行 `fids diag` 并按一下想用的键，把显示的 `lastKey` 填在这里 |

### AeroDataBox 密钥

在 RapidAPI 订阅 [AeroDataBox](https://rapid.aerodatabox.com/pricing)，把密钥放进 `~/.rapidapi/`，每个文件一个，文件名随意，权限 600。其他用户可读的文件会被跳过。增减密钥不用重启，下次下载时生效。

- 每次下载只用一个密钥，优先用剩余次数最多的，所以各密钥消耗均匀。被拒绝或用完时马上换下一个。
- 全部用完后换成 `fallback`，额度重置后自动换回来。剩余次数取自服务器的响应头，按文件名记在 `~/.config/e05-fids/quota.json`，不记录密钥内容。`fids status` 里的 `source` 和 `note` 显示当前情况。
- 徽章没连上或屏幕熄着时不下载，点亮后如果离上次下载已满间隔，就立刻更新，几秒内显示。熄屏期间照常用已下载的航班补满徽章。
- 离上次下载不满间隔时，在徽章上点标题不会提前下载。`fids refresh` 和 `fids show` 各用一次。
- 每次下载 2 单位。每 30 分钟一次、全天连着时，一个月要 2,880 单位：

| RapidAPI 套餐（2026-12 查到） | 每月单位 | 能用多久 |
|---|---|---|
| Basic，免费 | 400 | 约 4 天 |
| Pro，$8 | 5,000 | 整月 |
| Ultra，$40 | 50,000 | 整月 |

AeroDataBox 的[条款](https://aerodatabox.com/terms) 6.1.6 不允许用多个账号或密钥换取额外的免费额度。免费套餐还要求标明数据来源，所以没有共享航班号的航班在详情页底部显示 `DATA AERODATABOX`。

### 香港和桃园

香港和桃园用的是机场网站自己的公开数据，不需要密钥。它们不是有承诺的正式接口，格式可能变化。

### 其他机场

写一个程序，把下面的 JSON 打印到标准输出，再设 `"provider": "command", "command": ["/path/to/script"]`：

```json
{"airport": "SIN", "name": "Singapore", "timezone": "Asia/Singapore", "flights": [
  {"scheduled": "2026-12-29T20:15:00+08:00", "estimated": "2026-12-29T20:40:00+08:00",
   "number": "SQ12", "place": "LAX", "city": "Los Angeles", "airline": "Singapore Airlines",
   "gate": "A1", "terminal": "T3", "desk": "5", "status": "delayed", "footnote": "VIA NRT"}]}
```

必填 `scheduled`、`number`、`place`。`status` 可用 `scheduled`、`estimated`、`boarding soon`、`boarding`、`final call`、`gate closed`、`departed`、`delayed`、`cancelled`。

## 构建固件

测试不依赖徽章、SDK 或 Docker，装好 Xcode 命令行工具就能运行：

```sh
firmware/test.sh                                  # 固件的协议、界面、电量、喇叭和关机流程
swift run --package-path daemon fids-check        # Mac 端，以及它和固件之间的互通
```

构建固件还需要以下内容，都不在本仓库里：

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

## 安全

蓝牙写入是开放的，没有配对和密钥，附近的任何设备都能改写屏幕内容。只用它显示公开信息。

## 许可

自己的代码和文档使用 [MIT 许可证](LICENSE)。字体、屏幕驱动等第三方内容不在此范围内，见 [THIRD_PARTY.md](THIRD_PARTY.md)。其中来自 E05 Rescue Assistant 的几个文件只允许非商业使用，所以整个固件也不能商用。
