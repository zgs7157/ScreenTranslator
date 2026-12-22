# ScreenTranslator iOS 版（v1.0.1）

iPhone 屏幕实时翻译：**ReplayKit 屏幕广播抓画面 → Vision 离线 OCR → 翻译 → 画中画浮窗显示译文**，同时保留手动「文本翻译」和「拍照 / 选图翻译」。

## 功能

- **实时屏幕翻译（主功能）**
  - 屏幕广播扩展（Broadcast Upload Extension）接收系统投屏帧，压成 JPEG 经 `127.0.0.1:47321` 传给主 App（不走 App Group，免费 Apple ID 签名也能用）。
  - 主 App 用 Vision 离线 OCR，对相同画面做缓存，只翻译变化的文字。
  - 译文画在 16:9 画中画（PiP）浮窗里，可悬浮在任意 App 之上；配合静音音频会话保持后台运行。
- **文本翻译**：输入单词 / 句子，8 种目标语言，历史记录，一键复制。
- **拍照 / 选图翻译**：相机拍照或从相册选图，离线 OCR 后整段翻译，原文 + 译文对照。
- **翻译引擎**：设备端 Apple 翻译（iOS 18+ 离线）/ 必应（免费免 Key，默认）/ 百度翻译（自填 AppID+密钥）/ OpenAI 兼容大模型（自填地址+Key+模型）。
- **中英双语界面**：设置里可切 跟随系统 / 中文 / English。

## 使用步骤（实时翻译）

1. 安装并信任签名证书后打开 App。
2. 在「实时」页点 **一键开始（画中画 + 屏幕广播）**（或点「只开启画中画浮窗」再单独开广播）。
3. 首次系统会弹出广播确认框，选 **ScreenTranslator 广播** → **开始直播**。
4. 切到要翻译的 App，译文会显示在画中画浮窗中，也可回 App 查看「当前译文」。

### 轻点背面 / 控制中心触发

- **轻点背面**：`设置 → 辅助功能 → 触控 → 轻点背面 → 轻点两下 → 选新建的快捷指令`
- **快捷指令**：打开「快捷指令」App → 新建 → 添加操作「打开 URL」→ 填 `screentranslator://start`
- 该链接会打开 App 并**自动开启画中画 + 拉起屏幕广播选择器**；也可以把快捷指令加到控制中心。
- 「一键开始」没弹出广播框时，点「实时」页里的圆形**系统广播按钮**手动选择 ScreenTranslator 广播。

## 签名与安装（未签名 IPA）

仓库 Release 里的 IPA 是**未签名**包，用 **Sideloadly** 配合自己的 Apple ID 签名安装即可（免费 Apple ID 7 天有效期），与项目里已有 `D:\app\Sideloadly` 工作流一致。App 内含一个屏幕广播扩展（`com.zgs7157.screentranslator.broadcast`），签名时两个 Bundle ID 会一起注册。Sideloadly 重签名后会把主包 ID 改成 `com.zgs7157.screentranslator.<TeamID>`，扩展随之变成 `<主包 ID>.broadcast`；App 运行时会从内嵌的 `PlugIns/*.appex` 动态读取扩展 ID，所以无需手动改包名。

## 构建

本机没有 macOS，工程通过 GitHub Actions 的 macOS 运行器云端编译（`.github/workflows/ios.yml`）：

- XcodeGen（`ios/project.yml`）生成 `ScreenTranslator.xcodeproj`
- `xcodebuild -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO`
- 打包为 `Payload/ScreenTranslator.app` → `ScreenTranslator-iOS-1.0.1-unsigned.ipa`
- 手动触发：GitHub 仓库 **Actions → Build iOS (unsigned IPA) → Run workflow**

本地若在 macOS 上：

```bash
brew install xcodegen
cd ios
xcodegen generate
open ScreenTranslator.xcodeproj   # 选真机 + 自己的 Team 运行
```

## 目录

```
ios/
  project.yml                     XcodeGen 工程描述（App + Broadcast 扩展两个 target）
  ScreenTranslator/
    App.swift  Theme.swift  L10n.swift  Models.swift
    Translator.swift              必应 / 百度 / 大模型
    AppleTranslate.swift          Apple 设备端翻译（iOS 18+）
    OCRService.swift              Vision 离线 OCR
    Live/
      LivePipeline.swift          收帧 → OCR → 翻译 → 画中画 总控
      FrameReceiver.swift         127.0.0.1:47321 TCP 收帧
      PiPController.swift         画中画浮窗 + 译文渲染 + 静音音频保活
      BroadcastPicker.swift       包装 RPSystemBroadcastPickerView，支持代码触发
    Views/                        Root / Live / Text / Photo / Settings
  ScreenTranslatorBroadcast/
    SampleHandler.swift           RPBroadcastSampleHandler：抓帧降采样 → JPEG → TCP 发送
    Info.plist
```

## 已知限制

- 系统限制：银行、DRM 视频等带防录屏保护的界面无法被抓屏。
- 画中画浮窗显示的是**整屏文字的译文卡片**，不是逐行盖回原位置（iOS 不允许第三方浮窗覆盖其他 App 的界面）。
- 设备端 Apple 翻译需要 iOS 18+，首次使用会请求下载语言包。
- 屏幕广播期间屏幕顶部会有系统的录屏状态提示，属于 iOS 正常行为。