# 第三方内容

[MIT 许可证](LICENSE)只覆盖本项目自己的代码和文档，不包括下面这些。

| 文件 | 来源 | 许可 |
|---|---|---|
| `firmware/fonts/*.ttf`，以及由它们生成的 `firmware/src/glyphs.inc` | [Barlow Condensed](https://github.com/jpt/barlow) | SIL OFL 1.1，见 `firmware/fonts/OFL.txt` |
| `firmware/src/han.inc`，由思源黑体的轮廓生成，字体文件本身不在仓库里 | [Noto Sans SC](https://github.com/google/fonts/tree/main/ofl/notosanssc) | SIL OFL 1.1，见 `firmware/fonts/NotoSansSC-OFL.txt` |
| `firmware/src/e05_diag.c`、`firmware/src/e05_diag.h` | [E05 Rescue Assistant](https://github.com/Binarytree200/E05-Private-DevKit) | [PolyForm Noncommercial 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0)，仅限非商业使用 |
| `firmware/src/e05_runtime.h`、`firmware/src/lcd_jd9855_recovered.c` | 同上，在本项目中有改动 | 同上 |
| `firmware/src/lcd_jd9855_init.inc` | 同上，内容是从 E05 原厂固件中提取的屏幕初始化数据 | 不在上述许可范围内，没有授权 |

`firmware/src/touch_axs5106.c` 的触摸读取流程、充电参数和电量曲线是对照 E05 原厂固件写成的，代码是本项目自己的。

构建固件还需要杰理 SDK、工具链，以及 E05 Rescue Assistant 里的板级补丁和封装工具。它们不在本仓库里，各自适用自己的条款。编译出的固件包含有这些内容，分发前请先确认有权这样做。

固件包开头的 R2 救援引导来自 E05 Rescue Assistant，救援入口有[源码](https://github.com/Binarytree200/E05-Private-DevKit/tree/main/outputs/E05-manual-recovery-R2)，条款见该项目的许可说明。

航班数据属于各数据来源，使用时请遵守它们的条款。
