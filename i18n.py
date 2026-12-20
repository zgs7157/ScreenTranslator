# -*- coding: utf-8 -*-
"""界面多语言：中文（默认）与 English。

用法：tr("中文原文")；EN 字典里没有的条目原样返回中文。
界面语言保存在 config.json 的 ui_lang 字段（"zh" / "en" / "auto"）。
"""

_CUR = "zh"

EN = {
    # ---- 主面板 ----
    "ScreenTranslator · 画面实时翻译": "ScreenTranslator · Live Screen Translation",
    "目标窗口": "Target window",
    "刷新": "Refresh",
    "识别与翻译": "Recognition & translation",
    "画面语言": "Screen language",
    "翻译成": "Translate into",
    "翻译引擎": "Engine",
    "设置…": "Settings…",
    "显示方式": "Display mode",
    "刷新间隔": "Refresh interval",
    "忽略标题栏 / 状态栏": "Ignore title bar / status bar",
    "字号": "Font scale",
    "开始翻译": "Start",
    "停止": "Stop",
    "就绪：选择要翻译的窗口后点“开始翻译”": "Ready: pick a window, then click Start",
    "运行中…（浮层已开启，鼠标可以直接穿透它操作原窗口）":
        "Running… (the overlay is click-through; you can operate the window normally)",
    "已停止": "Stopped",
    "界面语言": "Language",
    "接口设置已保存": "API settings saved",
    "运行中 · 识别 {a} 行 · 已翻译 {b} 行": "Running · {a} lines recognized · {b} lines translated",
    "识别 {a} 行 · 翻译失败：{b}": "{a} lines recognized · Translation failed: {b}",
    # ---- 选项 ----
    "自动（中/英）": "Auto (Chinese/English)",
    "英文": "English",
    "中文": "Chinese",
    "简体中文": "Simplified Chinese",
    "英语": "English",
    "日语": "Japanese",
    "韩语": "Korean",
    "百度大模型翻译（你已开通的 Key）": "Baidu LLM Translate (your activated key)",
    "百度翻译（100 万字符/月·快）": "Baidu Translate (1M chars/month · fast)",
    "本地模型（CodeForge·离线免费）": "Local model (CodeForge · offline & free)",
    "Azure 翻译 F0（需信用卡·最快）": "Azure Translator F0 (credit card required · fastest)",
    "必应翻译（免费·慢 1s）": "Bing Translate (free · ~1s)",
    "MyMemory（免费备用）": "MyMemory (free fallback)",
    "大模型（自填 API）": "LLM (custom API)",
    "就地覆盖原文": "In-place overlay",
    "底部字幕条": "Bottom subtitle bar",
    # ---- 托盘 ----
    "显示控制面板": "Show panel",
    "开始 / 停止": "Start / Stop",
    "退出": "Quit",
    "已最小化到托盘，仍在后台运行。": "Minimized to tray, still running in the background.",
    # ---- 提示框 ----
    "提示": "Notice",
    "请先选择一个仍打开着的窗口（可点“刷新”）。":
        "Please select a window that is still open (you can click Refresh).",
    "还没填百度大模型的凭证": "Baidu LLM credentials missing",
    "点“设置…”→ 第一组“百度大模型文本翻译”，填 APP ID（纯数字）和 API Keys 里那串 Key。":
        "Click Settings… → “Baidu LLM Text Translate”, then enter the numeric APP ID and the key from API Keys.",
    "还差百度密钥": "Baidu keys missing",
    "选了百度引擎但还没填 AppID / 密钥。\n\n点“设置…”填上，或者先用“必应翻译”顶着。":
        "You chose the Baidu engine but AppID / secret key is empty.\n\nClick Settings… to fill them in, or use Bing Translate for now.",
    "本地模型没启动": "Local model is not running",
    "连不上 {u}\n\n先打开 CodeForge 把模型跑起来，或者双击软件目录里的“启动本地模型服务.bat”（会加载 7B 模型，约 20 秒）。":
        "Cannot connect to {u}\n\nStart the model in CodeForge first, or run “启动本地模型服务.bat” in the app folder (loads the 7B model, about 20 seconds).",
    "还差 Azure Key": "Azure key missing",
    "选了 Azure 引擎但还没填 Key。\n\n点“设置…”填上 Key 和区域（Region），或者先用“必应翻译”顶着。":
        "You chose the Azure engine but the key is empty.\n\nClick Settings… to fill in Key and Region, or use Bing Translate for now.",
    # ---- 接口设置窗口 ----
    "接口设置": "API Settings",
    "百度翻译开放平台（推荐·无需信用卡）": "Baidu Translate Open Platform (recommended · no credit card)",
    "fanyi-api.baidu.com 控制台里的 APP ID": "APP ID from the fanyi-api.baidu.com console",
    "对应的密钥": "Corresponding secret key",
    "密钥": "Secret key",
    "测试百度": "Test Baidu",
    "百度大模型文本翻译（控制台 API Keys 里的 Key）": "Baidu LLM Text Translate (key from console API Keys)",
    "开发者信息里的 APP ID（纯数字）": "APP ID from developer info (digits only)",
    "API Keys 管理里创建的那串 Gd0… / sk-…": "The Gd0… / sk-… key created in API Keys",
    "可选：开发者信息里的密钥，签名过不去时再填": "Optional: secret from developer info, if signing fails",
    "密钥（可选）": "Secret (optional)",
    "测试百度大模型": "Test Baidu LLM",
    "Azure Translator（F0 免费层·需信用卡验证）": "Azure Translator (F0 free tier · credit card verification)",
    "Azure 门户 → Translator 资源 → 密钥和终结点 → KEY 1":
        "Azure portal → Translator resource → Keys and Endpoint → KEY 1",
    "例如 eastasia / global（资源的“位置/区域”）": "e.g. eastasia / global (resource Location/Region)",
    "密钥 Key": "Key",
    "区域 Region": "Region",
    "测试连接": "Test connection",
    "大模型（OpenAI 兼容，可选）": "LLM (OpenAI compatible, optional)",
    "例如 https://open.bigmodel.cn/api/paas/v4 或 http://127.0.0.1:11434/v1":
        "e.g. https://open.bigmodel.cn/api/paas/v4 or http://127.0.0.1:11434/v1",
    "例如 glm-4-flash / deepseek-chat / qwen2.5:7b": "e.g. glm-4-flash / deepseek-chat / qwen2.5:7b",
    "接口地址 base_url": "Base URL",
    "模型名": "Model",
    "先填 Key": "Enter a key first",
    "正在测试…": "Testing…",
    "连接正常：": "Connection OK: ",
}


def set_lang(lang):
    """lang: "zh" / "en" / "auto"（auto 由调用方解析后再传进来）。"""
    global _CUR
    _CUR = "en" if str(lang).lower().startswith("en") else "zh"


def get_lang():
    return _CUR


def tr(zh):
    if _CUR == "en":
        return EN.get(zh, zh)
    return zh