import SwiftUI
import UIKit

struct TextTranslateView: View {
    @AppStorage("uiLang") private var uiLang = "auto"
    @AppStorage("sourceLang") private var sourceLang = "auto"
    @AppStorage("targetLang") private var targetLang = "zh-Hans"

    @State private var input = ""
    @State private var output = ""
    @State private var busy = false
    @State private var error = ""
    @State private var history: [HistoryItem] = HistoryStore.load()
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            STBackground()
            ScrollView {
                VStack(spacing: 14) {
                    inputCard
                    if !output.isEmpty || !error.isEmpty {
                        outputCard
                    }
                    if !history.isEmpty {
                        historyCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                STSectionTitle(text: L.t("输入文字", "Input", uiLang))
                Spacer()
                if !input.isEmpty {
                    Button {
                        input = ""
                        output = ""
                        error = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Color.stSub)
                    }
                    .buttonStyle(.plain)
                }
            }

            ZStack(alignment: .topLeading) {
                if input.isEmpty {
                    Text(L.t("输入单词或句子…", "Type a word or sentence…", uiLang))
                        .font(.system(size: 17))
                        .foregroundColor(Color.stSub.opacity(0.7))
                        .padding(.top, 8)
                        .padding(.leading, 6)
                }
                TextEditor(text: $input)
                    .focused($focused)
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 17))
                    .foregroundColor(Color.stText)
                    .frame(minHeight: 110, maxHeight: 200)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x0a1628)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.stBorder, lineWidth: 1))

            HStack(spacing: 8) {
                LangMenu(title: Langs.name(sourceLang, ui: uiLang), options: Langs.sources, selected: $sourceLang)
                Button {
                    swapLangs()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color.stCyan)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.stCyan.opacity(0.12)))
                }
                .buttonStyle(.plain)
                LangMenu(title: Langs.name(targetLang, ui: uiLang), options: Langs.targets, selected: $targetLang)
            }

            Button {
                runTranslate()
            } label: {
                HStack(spacing: 8) {
                    if busy {
                        ProgressView().tint(Color(hex: 0x04121f))
                    }
                    Text(busy ? L.t("翻译中…", "Translating…", uiLang) : L.t("翻译", "Translate", uiLang))
                }
            }
            .buttonStyle(STPrimaryButtonStyle())
            .disabled(busy || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
        }
        .stCard()
    }

    private var outputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                STSectionTitle(text: L.t("译文", "Translation", uiLang))
                Spacer()
                if !output.isEmpty {
                    CopyButton(text: output, uiLang: uiLang)
                }
            }
            if !output.isEmpty {
                Text(output)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(Color.stText)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if !error.isEmpty {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundColor(Color.stDanger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .stCard()
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                STSectionTitle(text: L.t("最近记录", "Recent", uiLang))
                Spacer()
                Button {
                    HistoryStore.clear()
                    history = []
                } label: {
                    Text(L.t("清空", "Clear", uiLang))
                        .font(.system(size: 12))
                        .foregroundColor(Color.stSub)
                }
                .buttonStyle(.plain)
            }
            ForEach(history.prefix(20)) { item in
                Button {
                    input = item.original
                    output = item.translated
                    error = ""
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.original)
                            .font(.system(size: 12))
                            .foregroundColor(Color.stSub)
                            .lineLimit(1)
                        Text(item.translated)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Color.stText)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                if item.id != history.prefix(20).last?.id {
                    Divider().background(Color.stBorder)
                }
            }
        }
        .stCard()
    }

    // MARK: - 动作

    private func swapLangs() {
        if sourceLang == "auto" {
            let guess = (targetLang == "en") ? "zh-Hans" : "en"
            sourceLang = guess
            targetLang = (guess == "zh-Hans") ? "en" : "zh-Hans"
        } else {
            let s = sourceLang
            sourceLang = targetLang
            targetLang = s
        }
        if !output.isEmpty {
            input = output
            output = ""
            error = ""
        }
    }

    private func runTranslate() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        focused = false
        busy = true
        error = ""
        let from = sourceLang
        let to = targetLang
        Task {
            do {
                let out = try await LivePipeline.shared.translateOnce(text)
                await MainActor.run {
                    output = out
                    busy = false
                    HistoryStore.add(original: text, translated: out, from: from, to: to)
                    history = HistoryStore.load()
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    self.busy = false
                }
            }
        }
    }
}