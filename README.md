# 实时同传助手

`实时同传助手` 是一个面向 macOS 的实时语音翻译与双语字幕工具。它可以把麦克风讲话、会议声音、视频课程或其他系统音频实时转写成原文字幕，并同步翻译成目标语言，适合会议同传、网课听译、视频字幕、跨语言聊天和日常沟通时长期悬浮在屏幕边缘使用。

当前版本：`1.0`

## 界面预览

### 麦克风实时语音翻译

![麦克风实时语音翻译](https://github.com/chinariicii/realtime-interpreter-assistant/releases/download/v1.0/screenshot-realtime-voice-translation.png)

### 系统音频实时同传

![系统音频实时同传](https://github.com/chinariicii/realtime-interpreter-assistant/releases/download/v1.0/screenshot-system-audio-subtitles.png)

### 悬浮字幕模式

![悬浮字幕模式](https://github.com/chinariicii/realtime-interpreter-assistant/releases/download/v1.0/screenshot-floating-subtitle-overlay.png)

## 主要功能

- 实时语音翻译：边说边转写原文，并同步生成目标语言字幕
- 麦克风输入：适合自己讲话、线下交流、会议发言和课堂讨论
- 系统音频输入：适合翻译电脑里正在播放的会议、视频、直播或课程声音
- 源语言和目标语言一键互换，减少反复选择语言的操作
- 双栏、时间线、仅译文三种字幕显示模式，适配不同窗口大小
- 隐藏标题栏、窗口置顶、背景颜色和不透明度设置，方便作为悬浮字幕使用
- 字幕字号、颜色、透明度调节，适合投屏、录屏和长时间阅读
- 原文与译文导出为 `Word / TXT / Markdown`，便于整理会议纪要或学习笔记
- 支持中文、英文、泰文、俄文、意大利文、日文、法文、德文、西班牙文、韩文
- 优先使用系统本地语音识别和系统翻译资源；缺少本地识别资源时按系统能力回退

## 下载

推荐从 GitHub Releases 下载：

- `realtime-interpreter-assistant-v1.0-macOS.dmg`
- `realtime-interpreter-assistant-v1.0-macOS.zip`

当前发布包是社区版，没有 Apple Developer ID 公证。首次打开前需要按安装说明移除 quarantine 隔离属性。

## 安装

1. 下载并打开 `realtime-interpreter-assistant-v1.0-macOS.dmg`
2. 把 `实时同传助手.app` 拖到 `Applications`
3. 如果 macOS 拦截首次打开，在“终端”执行：

   ```bash
   xattr -dr com.apple.quarantine "/Applications/实时同传助手.app"
   ```

4. 再打开应用，并按系统提示授权：
   - 屏幕录制：系统音频模式需要
   - 麦克风：麦克风模式需要
   - 语音识别：所有识别模式都需要

最低系统版本：`macOS 26+`

安装图文说明见：[docs/install-guide.md](docs/install-guide.md)。

## 芯片支持

发布包是 Universal macOS 包，一个 DMG 同时包含：

- `arm64`：Apple Silicon，适用于 M1/M2/M3/M4 等 Mac
- `x86_64`：Intel Mac

用户不需要区分芯片型号下载不同文件。

## 本地构建

```bash
swift build
swift test
swift run OfflineInterpreterChecks
./scripts/open_app.sh --rebuild
```

生成社区版 ZIP / DMG：

```bash
ALLOW_DEV_SIGNING=1 ./scripts/build_release_zip.sh
ALLOW_DEV_SIGNING=1 ./scripts/build_release_dmg.sh
```

生成结果：

```bash
dist/realtime-interpreter-assistant-v1.0-macOS.zip
dist/realtime-interpreter-assistant-v1.0-macOS.dmg
```

如果要生成用户下载后可直接打开、无需手动移除 quarantine 的正式分发包，需要 Apple Developer Program、`Developer ID Application` 证书和 Apple notarization：

```bash
./scripts/release_public.sh
```

## 项目结构

- `Sources/OfflineInterpreterKit`：语音识别、翻译、音频采集、资源检查、导出和朗读
- `Sources/OfflineInterpreterApp`：SwiftUI 主窗口和字幕界面
- `Sources/OfflineInterpreterChecks`：基础 smoke checks
- `scripts/build_release_zip.sh`：构建 Universal ZIP
- `scripts/build_release_dmg.sh`：构建拖拽式 DMG
- `scripts/release_github_community.sh`：发布社区版 GitHub Release
- `scripts/notarize_release.sh`：Apple notarization 流程

## 说明

- 应用不会把额外语言模型打包进安装包，系统翻译语言包由用户自己的 macOS 下载和管理。
- 系统音频依赖 macOS ScreenCaptureKit 和屏幕录制权限。
- 不同语言是否支持完整离线语音识别，取决于用户机器上已有的 Apple 语音识别资源。

## 致谢

本项目基于 `leoyoyofiona/ZH-EN-TH-translate` 的思路和早期实现继续开发，并作为独立增强版 App 发布。原项目地址：

https://github.com/leoyoyofiona/ZH-EN-TH-translate

许可和来源说明见：[NOTICE.md](NOTICE.md)。
