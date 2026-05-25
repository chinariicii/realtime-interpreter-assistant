# 实时同传助手安装指南

适用于 `实时同传助手 1.0` 社区版安装包。

## 下载文件

从 GitHub Releases 下载：

- `realtime-interpreter-assistant-v1.0-macOS.dmg`
- `realtime-interpreter-assistant-v1.0-macOS.zip`

推荐普通用户下载 DMG。

## 安装步骤

1. 双击打开 `realtime-interpreter-assistant-v1.0-macOS.dmg`
2. 把 `实时同传助手.app` 拖到 `Applications`
3. 打开“终端”，执行：

   ```bash
   xattr -dr com.apple.quarantine "/Applications/实时同传助手.app"
   ```

4. 打开 `实时同传助手`
5. 按系统提示授权：
   - 屏幕录制
   - 麦克风
   - 语音识别

## 为什么需要终端命令

当前发布包没有 Apple Developer ID 和 Apple notarization。macOS 会把从浏览器下载的未公证 App 标记为隔离状态，首次打开可能被 Gatekeeper 拦截。

执行下面的命令只是在本机移除这个下载隔离标记：

```bash
xattr -dr com.apple.quarantine "/Applications/实时同传助手.app"
```

这是很多 GitHub 社区版 macOS App 常用的分发方式。正式公证版需要 Apple Developer Program 账号和 Developer ID 证书。

## 权限说明

- `麦克风`：使用麦克风实时识别语音
- `屏幕录制`：使用系统音频模式时捕捉应用或系统声音
- `语音识别`：调用 Apple Speech framework 生成原文字幕

如果权限授权后仍异常，可以在系统设置中删除对应权限记录后重新打开 App 授权。

## 芯片说明

发布包是 Universal app，同时支持：

- Apple Silicon：`arm64`
- Intel Mac：`x86_64`

不需要下载两个不同版本。
