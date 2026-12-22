import SwiftUI
import UIKit

struct SettingsView: View {
    @AppStorage("uiLang") private var uiLang = "auto"
    @AppStorage("engine") private var engine = "bing"
    @AppStorage("sourceLang") private var sourceLang = "auto"
    @AppStorage("targetLang") private var targetLang = "zh-Hans"
    @AppStorage("baiduAppId") private var baiduAppId = ""
    @AppStorage("baiduKey") private var baiduKey = ""
    @AppStorage("llmBase") private var llmBase = ""
    @AppStorage("llmKey") private var llmKey = ""
    @AppStorage("llmModel") private var llmModel = ""

    @State private var testText = "Hello, world! 你好，世界！"
    @State private var testOut = ""
    @State private var testErr = ""
    @State private var testing = false

    var body: some View {
        ZStack {
            STBackground()
            ScrollView {
                VStack(spacing: 14) {
                    uiCard
                    engineCard
                    if engine == "baidu" {
                        baiduCard
                    }
                    if engine == "llm" {
                        llmCard
                    }
                    testCard
                    aboutCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    // MARK: - 界面语言

    private var uiCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            STSectionTitle(text: L.t("界面语言", "Interface language", uiLang))
            HStack(spacing: 8) {
                langPill(code: "auto", title: L.t("跟随系统", "System", uiLang))
                langPill(code: "zh", title: "中文")
                langPill(code: "en", title: "English")
            }
        }
        .stCard()
    }

    private func langPill(code: String, title: String) -> some View {
        Button {
            uiLang = code
        } label: {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(uiLang == code ? Color(hex: 0x04121f) : Color.stText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(uiLang == code ? Color.stCyan : Color(hex: 0x0a1628))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(uiLang == code ? Color.stCyan : Color.stBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 翻译引擎

    private var engineCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            STSectionTitle(text: L.t("翻译引擎", "Translation engine", uiLang))
            ForEach(EngineKind.allCases) { kind in
                Button {
                    engine = kind.rawValue
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: engine == kind.rawValue ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(engine == kind.rawValue ? Color.stCyan : Color.stSub)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title(uiLang))
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Color.stText)
                            Text(subtitle(kind, uiLang))
                                .font(.system(size: 12))
                                .foregroundColor(Color.stSub)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
            Divider().background(Color.stBorder)
            HStack(spacing: 8) {
                LangMenu(title: Langs.name(sourceLang, ui: uiLang), options: Langs.sources, selected: $sourceLang)
                LangMenu(title: Langs.name(targetLang, ui: uiLang), options: Langs.targets, selected: $targetLang)
            }
            Text(L.t("上面是默认源语言 / 目标语言，文本、拍照、实时翻译都使用它。",
                     "These are the default source / target languages used everywhere.",
                     uiLang))
                .font(.system(size: 12))
                .foregroundColor(Color.stSub.opacity(0.85))
        }
        .stCard()
    }

    private func subtitle(_ kind: EngineKind, _ ui: String) -> String {
        switch kind {
        case .apple:
            return L.t("使用系统 Translation 框架，完全离线，需 iOS 18+ 并下载语言包",
                       "Apple Translation framework, fully offline, needs iOS 18+ and language packs", ui)
        case .bing:
            return L.t("无需任何密钥，国内可直连，默认推荐",
                       "No key required, works out of the box", ui)
        case .baidu:
            return L.t("需填写百度翻译开放平台 AppID 和密钥",
                       "Needs Baidu Translate AppID and key", ui)
        case .llm:
            return L.t("DeepSeek / 智谱 / OpenAI 等兼容接口，需自备地址和 Key",
                       "DeepSeek / GLM / OpenAI compatible endpoint, bring your own URL and key", ui)
        }
    }

    private var baiduCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            STSectionTitle(text: L.t("百度翻译设置", "Baidu settings", uiLang))
            TextField(L.t("AppID", "AppID", uiLang), text: $baiduAppId)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .stField()
            SecureField(L.t("密钥", "Secret key", uiLang), text: $baiduKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .stField()
            Text(L.t("在 fanyi-api.baidu.com 控制台创建「通用文本翻译」应用即可获得 AppID 和密钥。",
                     "Create a “General Text Translation” app at fanyi-api.baidu.com to get the AppID and key.",
                     uiLang))
                .font(.system(size: 12))
                .foregroundColor(Color.stSub.opacity(0.85))
        }
        .stCard()
    }

    private var llmCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            STSectionTitle(text: L.t("大模型设置", "LLM settings", uiLang))
            TextField(L.t("接口地址，如 https://api.deepseek.com/v1", "Base URL, e.g. https://api.deepseek.com/v1", uiLang), text: $llmBase)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .keyboardType(.URL)
                .stField()
            SecureField(L.t("API Key", "API key", uiLang), text: $llmKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .stField()
            TextField(L.t("模型名，如 deepseek-chat / glm-4-flash", "Model, e.g. deepseek-chat / glm-4-flash", uiLang), text: $llmModel)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .stField()
        }
        .stCard()
    }

    // MARK: - 试译

    private var testCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            STSectionTitle(text: L.t("试译一句", "Test translation", uiLang))
            TextField(L.t("输入测试文字", "Test text", uiLang), text: $testText)
                .stField()
            Button {
                runTest()
            } label: {
                HStack(spacing: 8) {
                    if testing {
                        ProgressView().tint(Color(hex: 0x04121f))
                    }
                    Text(testing ? L.t("正在测试…", "Testing…", uiLang) : L.t("测试当前引擎", "Test current engine", uiLang))
                }
            }
            .buttonStyle(STPrimaryButtonStyle())
            .disabled(testing)
            if !testOut.isEmpty {
                Text(testOut)
                    .font(.system(size: 15))
                    .foregroundColor(Color.stText)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if !testErr.isEmpty {
                Text(testErr)
                    .font(.system(size: 13))
                    .foregroundColor(Color.stDanger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .stCard()
    }

    private func runTest() {
        let text = testText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !testing else { return }
        testing = true
        testOut = ""
        testErr = ""
        Task {
            do {
                let out = try await LivePipeline.shared.translateOnce(text)
                await MainActor.run {
                    testOut = out
                    testing = false
                }
            } catch {
                await MainActor.run {
                    testErr = error.localizedDescription
                    testing = false
                }
            }
        }
    }

    // MARK: - 关于

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            STSectionTitle(text: L.t("关于", "About", uiLang))
            InfoRow(label: L.t("版本", "Version", uiLang), value: "1.0.0 (iOS)")
            InfoRow(label: L.t("开源协议", "License", uiLang), value: "MIT")
            Link(destination: URL(string: "https://github.com/zgs7157/ScreenTranslator")!) {
                Text("github.com/zgs7157/ScreenTranslator")
                    .font(.system(size: 13))
                    .foregroundColor(Color.stCyan)
            }
            Text(L.t("抓屏由 ReplayKit 屏幕广播完成，OCR 本地离线，译文由所选引擎处理。",
                     "Screen capture uses ReplayKit Broadcast; OCR is offline; text is translated by the chosen engine.",
                     uiLang))
                .font(.system(size: 12))
                .foregroundColor(Color.stSub.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
        .stCard()
    }
}