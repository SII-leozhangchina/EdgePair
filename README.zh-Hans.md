<p align="center"><img src="Docs/Icon.png" width="92" alt=""></p>
<h1 align="center">EdgePair</h1>
<p align="center">两个账户同时登录时，检查和恢复 Apple 原生通用控制。<br>
<a href="README.md">English</a> · <a href="LICENSE">MIT 开源许可</a></p>

<p align="center">
  <strong>欢迎一起开发 EdgePair！</strong> 你可以在 <a href="https://github.com/SII-leozhangchina/EdgePair/issues">Issues</a> 里分享想法，也可以直接提交 <a href="https://github.com/SII-leozhangchina/EdgePair/pulls">Pull Request</a>。<br>
  如果 EdgePair 帮到了你，别忘了给项目点个 ⭐ <strong>Star</strong>！
</p>

**Mac mini 实验版本**　[1.2.0 发现诊断](https://github.com/SII-leozhangchina/EdgePair/tree/milestones/v1.2.0) · [1.4.1 扩展屏结束后恢复布局](https://github.com/SII-leozhangchina/EdgePair/tree/milestones/v1.4.1) · [下载和校验](https://github.com/SII-leozhangchina/EdgePair/tree/builds)

本分支保留 1.0.0。两个实验版都无法强制另一台 Mac 接纳本机。即使两端已经同步屏幕排列，键鼠仍可能无法跨屏。

<p align="center">
<img src="Docs/dark.png" width="42%" alt="深色模式下的已连接界面">
<img src="Docs/ready.png" width="42%" alt="符合重连条件的界面">
</p>

EdgePair 是一个原生 macOS 菜单栏应用。在 Mac mini 上运行即可，另一台 Mac 无需安装。设备认证、连接建立、键盘和触控板输入都由 Apple 原生通用控制负责。

**实验性功能。** 早期原型在两个账户同时登录时成功恢复过一次连接，用户确认跨屏、键入、返回都正常。写入前，另一台 Mac 已自行把 mini 加回同步组。工具无法强制对端这么做。一次观察无法证明写入是必要条件，也不足以估算成功率。打包版通过了只读实机检查、历史回放和隔离测试。

## 安装与适用范围

[下载 Apple 芯片版 1.0.0](https://github.com/SII-leozhangchina/EdgePair/raw/refs/heads/builds/EdgePair-1.0.0-arm64.zip) · [校验值](https://github.com/SII-leozhangchina/EdgePair/blob/builds/SHA256SUMS)

应用采用本地临时签名，未经 Developer ID 公证。如果 macOS 拦截下载版，建议按文末步骤从源码编译，保留系统安全设置。

- 菜单栏和只读检查的编译目标为 Apple 芯片、macOS 14 或更新版本。不同构建的日志和可用信息可能不同。
- 布局读写仅在已核对的 Mac mini 机型标识 `Mac18,5` 和系统构建 `26B131` 上开放。实测系统报告 macOS 27.2.1。其他组合仅提供只读诊断。
- 需要两台 Mac 之前已成功连接过，mini 有两个已登录的图形会话，登录记录一致，当前用户在实体桌面解锁。首次配对、多个对端、记录不清或已有布局时，工具会停止重建。

## 日常使用

1. 打开应用，点菜单栏的重叠矩形可再次查看。打开和刷新只读取本机状态。连接记录可能有延迟，「连接详情」里可核对事件时间。活动通知值不能单独判断能否跨屏。
2. 正常使用时无需操作。下次自然断开后，让两台 Mac 保持唤醒和解锁。在符合条件时选择「准备重连」，阅读影响并确认「开始重连」。
3. 应用最多等待 30 分钟，期间可以停止。关闭面板不会取消任务。写入后请保持会话不变，等待约 25 秒核对结果。两端屏幕排列或输入焦点可能改变。
4. 出现新连接后，从 MacBook 跨入 mini，在空白文档键入几个字，再移回指针。应用不采集按键内容。

## 工作原理与回退

两台设备能互相通信时，可能尚未进入同一同步组。双方已在同组时，也可能缺少屏幕间的链接。直接恢复旧快照，可能在合并时被较新的空布局覆盖。

EdgePair 在最近 24 小时的当前账户日志中，确认唯一设备从已连接变为空集合。它核对双方同步名单、连接视图、前台会话和进程。在最新空布局上重新添加上一条有效链接，并验证原生摘要、编解码和双向合并结果。每次确认操作最多提交一个候选，仅改动当前用户、当前主机的 `com.apple.universalcontrol` 域中 `Configuration` 与 `ConfigurationID` 两项。使用的是未公开的系统布局格式。

写入前会把两份数据存到 `~/Library/Application Support/EdgePair/Backups/`，可从菜单打开。备份包含设备标识，请勿上传。若没有确认到新连接，且连接集合仍为空、会话没有变化、现值仍与候选一致，程序会尝试自动回退。崩溃、日志不足或其他程序改动都可能使回退中止。

仅当两端均已断开、存在唯一匹配备份时，才能在「连接详情」中选择「查看回退选项」。本机回退无法保证另一台 Mac 同时撤回已同步的状态。

应用没有网络客户端和遥测，不会重启服务、切换用户、改动系统登录记录或安装登录项。截图使用示例数据。反馈问题时请移除个人日志、偏好和设备标识。

## 从源码构建

在 Apple 芯片 Mac 上使用 Command Line Tools。完整构建在 Swift 6.4.2、macOS 27.2 SDK 上验证。辅助程序依赖对应系统框架符号，项目不分发 Apple 框架二进制文件。

```sh
git clone https://github.com/SII-leozhangchina/EdgePair.git
cd EdgePair
./Scripts/test.sh
./Scripts/build.sh
open .build/EdgePair.app
```

只读版可用 `./Scripts/build.sh --diagnostics-only`，不包含私有框架辅助程序。使用 `./Scripts/build.sh --previews` 可同时生成示例界面。测试使用合成日志与内存数据，不会触发真实重连。

EdgePair 是独立开源项目，与 Apple 无隶属关系。
