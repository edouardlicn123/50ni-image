# camera_platform

50ni-image 的本地 Flutter 插件（Kotlin / Android），**只做系统胶水**：

- 网络绑定（`requestNetwork` + `bindProcessToNetwork` + `NetworkCallback`）
- `MulticastLock`（SSDP 发现用）
- 前台 Service（下载保活，`dataSync`）
- `MediaStore` 落盘、权限、USB MTP

协议逻辑一律放在 `packages/protocol`（纯 Dart），不得写进本插件。

当前为 M0-6 骨架，只暴露一个 `platformVersion` 冒烟方法
（通道名 `dev.fiftyni.image/camera_platform`）。后续方法随 M2 / M5 / M6 增加。
