# EdgePair for Apple silicon

| Version | Mac mini experiment | Download | Source |
| --- | --- | --- | --- |
| 1.4.1 | Restore the layout after AirPlay ends · 扩展屏结束后恢复布局 | [ZIP](https://github.com/SII-leozhangchina/EdgePair/raw/refs/heads/builds/EdgePair-1.4.1-arm64.zip) | [Code](https://github.com/SII-leozhangchina/EdgePair/tree/milestones/v1.4.1) · [中文](https://github.com/SII-leozhangchina/EdgePair/blob/milestones/v1.4.1/README.zh-Hans.md) |
| 1.2.0 | Distinguish discovery from connection · 区分发现与接通 | [ZIP](https://github.com/SII-leozhangchina/EdgePair/raw/refs/heads/builds/EdgePair-1.2.0-arm64.zip) | [Code](https://github.com/SII-leozhangchina/EdgePair/tree/milestones/v1.2.0) · [中文](https://github.com/SII-leozhangchina/EdgePair/blob/milestones/v1.2.0/README.zh-Hans.md) |
| 1.0.0 | Initial layout recovery · 初版布局修复 | [ZIP](https://github.com/SII-leozhangchina/EdgePair/raw/refs/heads/builds/EdgePair-1.0.0-arm64.zip) | [Code](https://github.com/SII-leozhangchina/EdgePair/tree/1eedc31f1615aeccf018df11608b9ffab9b36555) · [中文](https://github.com/SII-leozhangchina/EdgePair/blob/1eedc31f1615aeccf018df11608b9ffab9b36555/README.zh-Hans.md) |

These experimental builds are ad hoc signed and unnotarized. Recovery is limited to `Mac18,5` on build `26B131`. Read the version-specific instructions before starting. Changes may sync to the other Mac. A layout alone cannot establish a keyboard and pointer connection. If macOS blocks the app, build from source with security settings intact.

以上版本均为实验版，使用临时签名，未经公证。主动恢复仅限机型 `Mac18,5` 和系统构建 `26B131`。运行前请阅读对应说明。布局可能同步到另一台 Mac，恢复排列仍有可能无法接通键鼠。连接正常时请保持现状。下载版若被拦截，请保留安全设置并从源码编译。

Download [SHA256SUMS](SHA256SUMS) beside the ZIP and check the matching line. 将校验文件与下载包放在同一目录，按下载版本核对。

```sh
grep -F '  EdgePair-1.4.1-arm64.zip' SHA256SUMS | shasum -a 256 -c -
```
