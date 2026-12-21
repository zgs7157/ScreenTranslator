# ScreenTranslator 手机版（Android）

ScreenTranslator 的 Android 版本：抓取手机屏幕 → 本地离线 OCR → 在线翻译 → 译文浮层盖回屏幕。界面与桌面版保持一致的深色科技风，支持 **中文 / English** 一键切换。

- 安装包：`ScreenTranslator-Android-1.0.0.apk`（约 44 MB，已签名，minSdk 26 / Android 8.0+，targetSdk 36）
- 包名：`com.zgs7157.screentranslator`
- 开源协议：MIT

## 功能

- **实时屏幕翻译**：MediaProjection 抓屏，ML Kit 中文识别模型离线 OCR（支持中文、英文、数字混排），支持 Android 14/15/16 的媒体投影前台服务规范。
- **两种显示模式**
  - 字幕条：底部半透明圆角字幕面板，可上下拖动，最多显示 4 行译文。
  - 就地覆盖：按 OCR 行框位置把译文盖回原文位置，不拦截触摸。
- **三种翻译引擎**
  - 必应翻译：免费、免 Key，国内可直连（默认）。
  - 百度翻译开放平台通用版：填自己的 AppID / Key。
  - 大模型：OpenAI 兼容接口（接口地址 / API Key / 模型名，可接智谱、DeepSeek、OpenAI、本地服务等）。
- **省电省流**：画面文字不变时复用上一次译文，只翻译新增/变化的行；相同句子本地缓存。
- **可调参数**：目标语言（中文简体 / English / 日本語 / 한국어 / Français / Deutsch / Español / Русский）、刷新间隔 300–2000 ms、译文大小 60%–180%。
- **试译一句**：不抓屏也能直接验证当前引擎是否可用。
- 浮层窗口带 `FLAG_SECURE`，不会被自己再次截入画面，避免“翻译自己的译文”。

## 使用方法

1. 安装并打开 Screentranslator，按需在「引擎设置」里填百度或大模型凭据（默认必应无需配置）。
2. 点「开始悬浮翻译」→ 授予「显示在其他应用上层」→ 授予通知权限 → 允许屏幕捕获 → 自动切到后台。
3. 切换到要翻译的应用（文档、网页、聊天、游戏等），译文会实时浮在屏幕上；字幕条可上下拖动。
4. 停止：点通知栏里的「停止翻译」，或回到 App 点「停止翻译」。

> 注意：带 `FLAG_SECURE` 的界面（部分银行、视频 App 的 DRM 画面）系统不允许抓屏，会显示黑屏，这是 Android 的安全限制。

## 源码与构建

工程在 `android/` 目录，纯 Java + Android Gradle Plugin 9.3.1，OCR 使用 `com.google.mlkit:text-recognition-chinese:16.0.1`（模型随 APK 打包，离线可用）。

```powershell
$env:JAVA_HOME = 'D:\app\jdk17\jdk-17.0.2'
Set-Location android
.\gradlew.bat assembleRelease
# 产物：app\build\outputs\apk\release\app-release.apk
```

签名配置在 `android/key.properties`（不入库）。

## 目录

```
android/app/src/main/java/com/zgs7157/screentranslator/
├─ MainActivity.java        主界面、权限流程、设置与试译
├─ TranslateService.java    前台服务：抓屏 → OCR → 翻译 → 浮层
├─ OverlayController.java   浮层窗口管理（字幕条 / 就地覆盖）
├─ SubtitleOverlayView.java 字幕条绘制与拖动
├─ InplaceOverlayView.java  就地覆盖绘制
├─ Translator.java          必应 / 百度 / 大模型 三种引擎
├─ Settings.java            配置持久化（密钥只存本机）
├─ StatusBus.java           服务 → 界面状态总线
└─ Ui.java                  中英双语与尺寸工具
```