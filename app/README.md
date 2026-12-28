# 50ni-image · Flutter App

V1 仅支持 Sony ILCE-7C（A7C）。本目录是 M0-6 的工程骨架，当前只有一个
接入 phonekit 主题的占位「连接相机」页。

## 目录

```
lib/
├── main.dart                  # 入口：初始化 phonekit L10n 后启动应用
├── app.dart                   # MaterialApp：phonekit 主题 + 语言控制器
├── l10n/tables.dart           # 应用自有翻译表（注入 phonekit L10n）
└── features/connect/          # 连接页（占位；M2 落地发现/配对）
```

后续按 `devdocs/IMPLEMENTATION_PLAN.md` §3.1 增加 `data/`、`features/liveview`、
`features/capture`、`features/gallery`、`features/settings`、`features/diagnostics`。

## 本地命令

工具链不在默认 PATH 时先设置（见根目录 `AGENTS.md` §8）：

```bash
export PATH="$HOME/flutter/bin:$HOME/opt/jdk-17/bin:$PATH"
export JAVA_HOME="$HOME/opt/jdk-17" ANDROID_HOME="$HOME/android-sdk"
```

```bash
flutter pub get
flutter analyze
flutter test
```

> 若环境设置了 `HTTP_PROXY` / `HTTPS_PROXY`，`flutter test` 需要
> `NO_PROXY=localhost,127.0.0.1`，否则 flutter_tester 的 WebSocket 会走代理而失败。
