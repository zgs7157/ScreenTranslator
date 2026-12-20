# ScreenTranslator · 指定窗口的画面实时翻译

抓取**你指定的那个应用窗口**画面 → 本地离线 OCR 识别文字 → 翻译 → 在原文位置盖上译文（或底部字幕条）。浮层置顶、点击穿透，不会挡住你操作原程序。

- 纯本地 OCR：用 Windows 自带的 `Windows.Media.Ocr`，不联网、不传图
- 浮层不干扰操作：置顶 + 点击穿透，鼠标点哪里还是点到原程序
- 四种翻译后端：百度大模型翻译 / 百度通用翻译 / 本地模型（离线免费）/ 必应网页版
- 打包版自带 Python 运行时，下载解压双击就能用，**不需要装 Python**

## 界面语言

支持中文 / English 两套界面。控制面板左上角下拉框可随时切换（即时生效，写入 config.json 的 `ui_lang`）；`ui_lang: "auto"` 时中文系统显示中文，其他系统显示英文。

## 下载

到 [Releases](https://gitee.com/zgsppp/ScreenTranslator/releases/tag/v1.0.3) 的“发行版附件”里下其中任意一个：

| 文件 | 大小 | 说明 |
|---|---|---|
| `ScreenTranslator-Setup-1.0.3.exe` | 约 30 MB | **安装版**：双击安装，自动装到 `D:\app\ScreenTranslator`（没有 D 盘则装到 Program Files），带卸载程序，卸载在“设置 → 应用”里 |
| `ScreenTranslator-v1.0.3-win64.zip` | 约 42 MB | **绿色版**：解压即用，不写注册表 |

两个都不创建任何快捷方式；都用 `ScreenTranslator.exe` 启动。

系统要求：Windows 10 1809 及以上（抓帧用 Windows Graphics Capture，OCR 用系统 API），需要系统装有对应语言的 OCR 语言包（中文 `zh-Hans-CN`、英文 `en-US` 一般自带）。

![就地覆盖](效果-就地覆盖.png)

![字幕条](效果-字幕条.png)

> 打包版的 cv2 是占位模块（仅 `windows_capture` 的存图函数会用到，本程序不调用），所以包体从 271 MB 压到 95 MB。


## 快速开始

1. 打包版双击 `ScreenTranslator.exe`；源码版双击 `启动.bat`（无黑框启动）
2. 顶部“目标窗口”下拉框里选要翻译的窗口（新开的窗口点“刷新”）
3. 选“画面语言”和“翻译成”，点 **开始翻译**
4. 想停就点“停止”，关窗口只是收进托盘，托盘菜单里可退出

## 两种显示方式

- **就地覆盖原文**：每行原文的位置盖上深色底 + 中文译文，适合看文档、网页、软件界面
- **底部字幕条**：只在窗口底部显示最近 3 行译文，适合看视频、游戏剧情

“忽略标题栏 / 状态栏”默认开启，会自动跳过窗口顶部约 7.5% 和底部约 5% 的区域，避免把菜单栏、进度条之类的噪音也翻译了。

## 翻译引擎

| 引擎 | 是否需要 Key | 说明 |
|---|---|---|
| **本地模型** | 不需要 | **零成本、离线**：直接复用 CodeForge 的 llama.cpp 服务，3B 约 1.5 s/整屏、7B 约 3 s/整屏 | **推荐（不用信用卡）**：个人认证后 100 万字符/月免费，一次请求送整屏多行，实测约 260 ms |
| Azure 翻译 F0 | 需要 | 微软正式 API，每月 200 万字符免费，延迟 100~300 ms；**注册要信用卡验证** |
| 必应翻译 | 不需要 | 免费兜底，国内直连；单次 0.7~1 s（服务端跑模型），整屏约 2~3 s |
| MyMemory | 不需要 | 备用，有每日额度，必应失败时自动切换 |
| 大模型（自填 API） | 需要 | OpenAI 兼容接口：智谱 `https://open.bigmodel.cn/api/paas/v4`、DeepSeek `https://api.deepseek.com/v1`、本地 Ollama `http://127.0.0.1:11434/v1`（Key 留空） |

### 百度有两个不同的接口，凭证别混用

| 通道 | 你要填的东西 | 在哪拿 |
|---|---|---|
| **百度大模型文本翻译**（新） | APP ID + API Key | 左侧「开发者信息」拿 APP ID；「API Key 管理」创建/复制 Key |
| **百度通用文本翻译**（老） | APP ID + 密钥（32 位） | 左侧「开发者信息」，且要先在「我的服务」里开通通用文本翻译 |

填错通道的典型表现：大模型那串 `Gd0…` 的 Key 填进“通用翻译”的密钥框，会一直报“没有填 AppID”或 52003。

### 百度翻译怎么拿 AppID / 密钥（不需要信用卡）

1. 打开 <https://fanyi-api.baidu.com/>，用百度账号登录 → 点“立即使用” → 注册为个人开发者
2. **做个人认证**（真实姓名 + 身份证号）：不做认证只有 5 万字符/月、QPS=1；认证后可在“我的服务”里切换到**高级版，100 万字符/月**、QPS=10
3. 进入“管理控制台”→ 创建应用（应用名随便填，服务器地址不用填）→ 拿到 **APP ID** 和 **密钥**
4. 软件里：翻译引擎选“百度翻译”→ 点“设置…”→ 填 AppID 和密钥 → 点**测试百度**，出现“连接正常：…”就可以了

> 每月 100 万字符 ≈ 3300 屏（一屏约 300 字符），日常用基本用不完。
> 另外腾讯云 TMT 号称每月 500 万字符免费，但 2026 年 10 月起已停发新的免费资源包，新号不一定能领到；有道智云是新用户送 100 元体验金。都不需要信用卡。

### Azure Translator F0 怎么拿 Key

1. 打开 <https://portal.azure.com> 登录（首次需要注册 Azure 账户，用手机号 + 信用卡做身份验证，**F0 层不扣费**）
2. 搜索 `Translator` → 创建 → 定价层选 **F0（Free，200 万字符/月）** → 区域选 `East Asia`
3. 资源创建好后进“密钥和终结点”，复制 **KEY 1** 和 **位置/区域**
4. 软件里：翻译引擎选“Azure 翻译 F0” → 点“设置…” → 填 Key 和区域 → 点**测试连接**，出现“连接正常：…”就通了

### 本地模型（复用 CodeForge，零成本离线）

如果你装了 CodeForge，不用另下任何东西：

1. 双击 `启动本地模型服务.bat`，按提示选 `1`（3B，快）或 `2`（7B，质量更好），等 15~25 秒加载完
   - 如果 CodeForge 已经在运行、模型也点了启动，跳过这步
2. 软件里翻译引擎选“本地模型（CodeForge·离线免费）”，点“开始翻译”
3. 服务地址默认 `http://127.0.0.1:18080/v1`（就是 CodeForge 的默认端口），要改在“设置…”里改

实测同一屏 6 行英文：

| 模型 | 单次耗时 | 译例（第 5 行 “The council approved the budget for the new terminal.”） |
|---|---|---|
| 3B（2.1 GB） | **1.45 s** | 委员会批准了新码头的预算。 |
| 7B（4.7 GB） | 3.0 s | 市议会批准了新码头的预算。 |

3B 质量已经够看懂界面和文档，7B 更通顺但慢一倍。两个模型都占 4.5 GB 左右显存，1060 6G 跑得动，但同时只能跑一个。

> 显存不够或者模型被占着，就退回百度（260 ms）或必应。

### 大模型引擎

点“设置…”填 base_url / API Key / 模型名即可。

## 整屏行数上限

没有上限。行数多时按字符数分块，交给引擎发多个请求（百度类 4000 字符/40 行一块，必应类 1500 字符/30 行一块，大模型类 1200 字符/18 行一块），
每块翻完立刻上屏，所以 30 行文档的体验是“先出前十几行，再补剩下的”，不会卡着等整屏翻完。

## 性能（本机实测，1920×1080 屏）

| 环节 | 耗时 | 说明 |
|---|---|---|
| 抓帧（WGC） | 10~20 ms | 只抓目标窗口 |
| 离线 OCR（单语言） | 30~150 ms | 1080p 全窗口，中/英各自约 110~150 ms |
| 离线 OCR（中英双引擎） | 250 ms | 自动模式下只在需要时同时跑两个引擎 |
| 必应翻译 单行 | ~1.0 s | **瓶颈在这里**：大部分是必应服务端在跑模型，本地网络只占 0.1 s |
| 必应翻译 整屏 3 行 | ~1.4 s | 多行用 `\|\|\|` 拼一次请求 |
| 必应翻译 整屏 6 行 | ~2.3 s | 并发多请求反而更慢（服务端限流） |
| 百度翻译 整屏 | **260 ms** | 预热连接后实测，比必应快约 4 倍 |
| 本地模型 3B 整屏 6 行 | **1.45 s** | 免费离线 |
| 本地模型 7B 整屏 6 行 | 3.0 s | 免费离线，质量最好 |
| 已翻译过的句子 | 0 ms | 按行缓存，画面不动就不再发请求 |

**端到端（选窗口→点开始→译文出现在屏幕上）**：本地 7B 约 6 s（含 1.2 s 建立抓帧/OCR），百度约 1.5 s，必应约 3~4 s。

所以观感是：**第一次整屏约 2~3 秒**（含首次取 token 1.2 s，已在启动时后台预取），
之后只有新增/变化的行才走网络。滚动、翻页时旧句子立即复用，新句子约 1~2 秒后补上。

想再快只能换引擎：官方翻译 API（百度 / 有道智云 / DeepL / 微软 Translator，100~300 ms，需要 Key）
或本地模型（Ollama，用“大模型”引擎 + `http://127.0.0.1:11434/v1`）。免费网页接口的 1~2 秒是它自己的模型延迟，客户端优化不掉。

## 已知限制

- **不能抓最小化的窗口**，也不吃独占全屏（游戏要开无边框窗口 / 窗口化）
- 走 Windows Graphics Capture，目标窗口被别的窗口挡住也能正常识别
- 点“停止”后浮层会立即清空并销毁，不会再有迟到的帧把旧译文画回来
- 中文识别依赖系统语言包；日语/韩语需要有对应 OCR 语言包（当前系统只装了 `en-US`、`zh-Hans-CN`）
- 全屏游戏建议用“底部字幕条”，就地覆盖在全屏场景下可能盖住画面主体

## 目录结构

```
main.py         界面 / 托盘 / 配置
capture.py      窗口枚举 + WGC 采集
ocr.py          Windows 离线 OCR 封装
translate.py    必应 / MyMemory / 大模型 三种引擎
overlay.py      置顶点击穿透浮层（就地覆盖 / 字幕条）
worker.py       采集→识别→翻译→输出 主循环
config.json     上次的窗口、语言、引擎等设置
诊断.bat        不开界面跑一遍抓帧+识别+翻译，排查问题用
```

## 环境

Python 3.13（`D:\app\ScreenTranslator\.venv`），依赖：PySide6、windows-capture、requests、pillow、winrt-*。
重装依赖：

```
.venv\Scripts\python.exe -m pip install PySide6 windows-capture requests pillow winrt-runtime ^
  winrt-Windows.Media.Ocr winrt-Windows.Graphics.Imaging winrt-Windows.Storage.Streams ^
  winrt-Windows.Foundation winrt-Windows.Globalization -i https://pypi.tuna.tsinghua.edu.cn/simple
```

## 自己打包

```bat
build.bat
```

做安装包（需要 Inno Setup 6）：

```bat
"C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer.iss
```

产物在 `installer\ScreenTranslator-Setup-1.0.3.exe`。

脚本会建虚拟环境、装依赖、调 PyInstaller 打包、再裁剪用不到的 Qt 组件，产物在 `release\ScreenTranslator\`。

打包参数里几个关键点：

- `--add-data "_stub;stub"` + `--exclude-module cv2`：用占位模块顶替 OpenCV，省 145 MB
- `--collect-all winrt_*`：WinRT 的 OCR 包是 namespace package，不显式收集会漏
- `trim_build.py`：删掉 `opengl32sw.dll`、`Qt6Pdf/Qml/Quick`、翻译文件等用不到的组件

## 自检

```bat
ScreenTranslator.exe --selftest
```

会挑一个普通窗口跑一遍抓帧 + OCR，结果写到同目录 `selftest.log`。注意 UWP 应用（设置、计算器）拿不到 `GraphicsCaptureItem`，自检会自动跳过。

## 许可证

[MIT](LICENSE)
