import SwiftUI
import Translation

/// Apple 设备端翻译（iOS 18+ Translation 框架）
@available(iOS 18.0, *)
final class AppleTranslate: ObservableObject {
    static let shared = AppleTranslate()

    @Published var configuration: TranslationSession.Configuration?
    private var session: TranslationSession?

    func prepare(from: String, to: String) {
        let target = Locale.Language(identifier: to)
        let source: Locale.Language? = (from == "auto") ? nil : Locale.Language(identifier: from)
        session = nil
        configuration = TranslationSession.Configuration(source: source, target: target)
    }

    func attach(_ s: TranslationSession) {
        session = s
    }

    func translate(_ text: String, from: String, to: String) async throws -> String {
        if session == nil {
            prepare(from: from, to: to)
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        guard let s = session else {
            throw TranslatorError("设备端翻译尚未就绪（首次使用需要在系统弹窗里下载语言包）")
        }
        do {
            let response = try await s.translate(text)
            return response.targetText
        } catch {
            session = nil
            throw TranslatorError("设备端翻译失败：\(error.localizedDescription)")
        }
    }
}

@available(iOS 18.0, *)
struct AppleTranslationHost: View {
    @StateObject private var apple = AppleTranslate.shared

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .translationTask(apple.configuration) { session in
                apple.attach(session)
            }
    }
}