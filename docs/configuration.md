[English](configuration.en.md) | 中文

# 配置

配置文件是 `~/.config/e05-fids/config.json`，缺少的字段使用默认值。用 `daemon/fids config` 编辑，保存后运行 `daemon/fids refresh` 生效。

| 字段 | 默认 | 说明 |
|---|---|---|
| `provider` | `"aerodatabox"` | `aerodatabox` 任意机场（要密钥）、`hkg` 等[不需要密钥的机场](#不需要密钥的机场)、`command` 自定义、`demo` 演示 |
| `airport` | `"PEK"` | `aerodatabox` 显示的机场，三字码 |
| `fallback` | `"hkg"` | `aerodatabox` 没有可用额度时换成哪个数据源，留空则保留上次的航班 |
| `refreshSeconds` | `1800` | 下载间隔，最小 30。两次下载之间，daemon 每 5 分钟用已下载的航班补满徽章，不消耗额度 |
| `refreshByProvider` | 见[下文](#不需要密钥的机场) | 个别数据源单独的下载间隔，最小 30，例如 `{"hkg": 120}`。没列出的保持默认值，没有默认值的用 `refreshSeconds`。作为 `fallback` 顶替时也按这里的间隔 |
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
| `language` | `"en"` | 徽章界面的语言，`"en"` 或 `"zh"`。用 `fids language` 改最方便 |
| `screenKey` | `0` | 哪个键控制亮灭屏，`0` 为上键。如果上下键反了，运行 `fids diag` 并按一下想用的键，把显示的 `lastKey` 填在这里 |

## 中文界面

运行 `daemon/fids language zh` 换成中文，`en` 换回英文，马上生效。中文由 daemon 按代码翻译后再发给徽章，对照表是 `daemon/Sources/FIDSCore/Chinese.swift`。

- 需要 1.2.0 或更高版本的固件。固件较旧时照常显示英文，日志里会有一行说明。
- 中文列表不显示登机口，把位置让给目的地。登机口在详情里看。
- 没有译名的目的地，列表显示三字码，详情显示英文。
- 固件较旧、字库里缺字时，用到这些字的名称改发英文，其余照常是中文。
- 徽章不保存语言设置，重启后先显示英文，收到第一份航班后变成中文。

徽章只带了用得到的汉字。增加译名后，要[重新生成字库](building.md#字库和预览图)，再重新构建固件。

## AeroDataBox 密钥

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

## 不需要密钥的机场

| `provider` | 机场 | 默认间隔（秒） | 数据里没有的 |
|---|---|---|---|
| `hkg` | 香港 | 300 | |
| `tpe` | 台北桃园 | 300 | 登机状态 |
| `hnd` | 东京羽田 | 600 | 国内线的值机柜台和次日航班 |
| `nrt` | 东京成田 | 300 | 经停地，次日的登机口 |
| `dxb` | 迪拜国际 | 600 | 值机柜台 |
| `osl` | 奥斯陆 | 300 | 航站楼、共享航班号、登机状态 |

它们不耗额度，间隔用 `refreshByProvider` 调整。羽田和迪拜每次下载的文件较大，所以默认间隔更长。

奥斯陆的数据是挪威机场公司的开放数据：[Flight data from Avinor](https://www.avinor.no)。它的[条款](https://partner.avinor.no/en/services/flight-data/)要求在航班旁边标明来源，所以列表和详情页底部都显示 `DATA FROM AVINOR`，`fids status` 里是完整的说明和网址。

其他几个用的是机场网站自己的公开数据，不是有承诺的正式接口，格式可能变化。羽田和成田的网站只写明允许个人使用（[羽田](https://tokyo-haneda.com/en/site_policy)、[成田](https://www.narita-airport.jp/zh-tc/copyright/)），公开展示或商用前请先看各自的条款。

## 其他机场

写一个程序，把下面的 JSON 打印到标准输出，再设 `"provider": "command", "command": ["/path/to/script"]`：

```json
{"airport": "SIN", "name": "Singapore", "timezone": "Asia/Singapore", "flights": [
  {"scheduled": "2026-12-29T20:15:00+08:00", "estimated": "2026-12-29T20:40:00+08:00",
   "number": "SQ12", "place": "LAX", "city": "Los Angeles", "airline": "Singapore Airlines",
   "gate": "A1", "terminal": "T3", "desk": "5", "status": "delayed", "via": "NRT", "footnote": "NH7012"}]}
```

必填 `scheduled`、`number`、`place`。`via` 是经停地，填三字码或名称。`status` 可用 `scheduled`、`estimated`、`boarding soon`、`boarding`、`final call`、`gate closed`、`departed`、`delayed`、`cancelled`。
