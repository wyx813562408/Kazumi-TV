<div align="center">
  <img src="assets/images/logo/tv_cat.svg" width="88" alt="Kazumi TV 猫形标志">
  <h1>Kazumi TV</h1>
  <p>用电视遥控器找番、追番，从上次停下的地方继续看。</p>
  <p><a href="https://github.com/wyx813562408/Kazumi-TV/releases/latest">下载 TV 安装包</a> · <a href="TV.md">使用与编译指南</a> · <a href="https://github.com/Predidit/Kazumi">原项目</a> · <a href="README.upstream.md">原版 README</a> · <a href="LICENSE">GPL-3.0</a></p>
</div>

**Kazumi TV 是 [Predidit/Kazumi](https://github.com/Predidit/Kazumi) 的非官方 Android TV 分支**，由 [@wyx813562408](https://github.com/wyx813562408) 独立维护。电视适配基于 Kazumi 2.5.1 的 [`50fa1d77`](https://github.com/Predidit/Kazumi/commit/50fa1d7702b914feb8a0234c589c1bfe207e0a07)。感谢 [Predidit](https://github.com/Predidit) 和[所有上游贡献者](https://github.com/Predidit/Kazumi/graphs/contributors) 开发并开源 Kazumi。

![Android 电视模拟器上的推荐页，顶部是当前番剧的预览，下方是两排可用方向键浏览的海报](static/screenshot/tv_home.png)

## 电视版做了哪些改动

沿用 Kazumi 的 Flutter 架构、规则引擎、追番和历史记录，以及基于 media_kit 的播放器。Android 层增加电视桌面入口、独立图标、全屏显示和遥控器按键处理。

| 场景 | 遥控器操作 |
| --- | --- |
| 找番 | 在顶部左右切换栏目，按下进入海报区。推荐和放送表每屏最多显示两行八列，白框标出焦点，顶部同步预览片名、评分和类型。 |
| 看更新 | 进入放送表，左右切换全周或某一天。按下选番，从第一排按上回到星期栏。 |
| 追番和续播 | 在详情页追番，从「我的」继续观看，或打开右上角的历史记录。返回列表时保留选中的海报。 |
| 播放 | 确定键暂停或继续，左右快退或快进，上键打开播放菜单，下键选集或换线。 |
| 自动换源 | 解析超时、媒体打开失败或持续缓冲无进展时，先尝试同源其他线路，再按片名、季数和集号查找备用来源，并带上原播放进度。[查看换源规则](TV.md#电视自动换源) |

电视版专注在线播放，保留正常播放缓冲，关闭离线下载入口和后台任务。已有下载文件会保留。普通版仍支持离线下载。

## 获取和运行

从 [Kazumi TV Releases](https://github.com/wyx813562408/Kazumi-TV/releases/latest) 下载适合电视系统的 APK 和校验文件，或按[编译与验证](TV.md#编译与验证)自行构建。上游 [Kazumi Releases](https://github.com/Predidit/Kazumi/releases) 提供原版应用。

> **从早期 TV 测试包迁移**　首次公开版启用了独立发布签名。若已安装调试签名的同包名 TV 测试版，请先备份需要保留的数据，再卸载测试版并安装公开版。卸载会清除本地数据。原版 Kazumi 可以保留。

- **设备**　提供 32 位 ARM（`armeabi-v7a`）和 64 位 ARM（`arm64-v8a`）两个安装包。请按电视系统支持的 ABI 选择。已在 Android 模拟器验证遥控器操作，并在一台运行 Android 9 的 Redmi X65T 上用 32 位测试包验证海报、搜索和解析超时后的同集自动换源播放。
- **安装**　电视版使用独立包名 `com.predidit.kazumi.tv`，可与原版共存。两者的本地数据相互独立。
- **首次使用**　请自行添加可信且有权使用的规则。片源、网络、系统 WebView 和硬件解码能力均会影响播放。

## 原项目与许可

- 本分支沿用 [GNU GPL 第 3 版](LICENSE)。仓库保留上游提交历史、[原版说明和致谢](README.upstream.md)及[第三方许可文件](licenses/)。
- 电视版使用独立的猫形标志。原版图标版权归 [Yuquanaaa](https://www.pixiv.net/users/66219277) 所有，Mi Sans 字体版权归小米所有。使用这些资源前请参阅[上游美术资源说明](README.upstream.md#美术资源)。截图中的番剧封面归各自权利人所有。
- 电视分支的改动由本仓库维护。反馈电视适配问题时，请注明设备型号、Android 版本、按键顺序和实际表现，避免将本分支特有的问题提交到上游。
