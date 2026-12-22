import Foundation

struct LangOption: Identifiable, Hashable {
    let code: String
    let zh: String
    let en: String
    var id: String { code }
}

enum Langs {
    static let targets: [LangOption] = [
        LangOption(code: "zh-Hans", zh: "中文（简体）", en: "Chinese (Simplified)"),
        LangOption(code: "en", zh: "英语", en: "English"),
        LangOption(code: "ja", zh: "日语", en: "Japanese"),
        LangOption(code: "ko", zh: "韩语", en: "Korean"),
        LangOption(code: "fr", zh: "法语", en: "French"),
        LangOption(code: "de", zh: "德语", en: "German"),
        LangOption(code: "ru", zh: "俄语", en: "Russian"),
        LangOption(code: "es", zh: "西班牙语", en: "Spanish"),
    ]

    static let sources: [LangOption] = [
        LangOption(code: "auto", zh: "自动检测", en: "Auto detect")
    ] + targets

    static func option(_ code: String) -> LangOption? {
        sources.first { $0.code == code } ?? targets.first { $0.code == code }
    }

    static func name(_ code: String, ui: String) -> String {
        guard let o = option(code) else { return code }
        return L.code(ui) == "zh" ? o.zh : o.en
    }

    /// 给大模型提示词用的语言名
    static func promptName(_ code: String) -> String {
        switch code {
        case "zh-Hans": return "简体中文"
        case "en": return "英语"
        case "ja": return "日语"
        case "ko": return "韩语"
        case "fr": return "法语"
        case "de": return "德语"
        case "ru": return "俄语"
        case "es": return "西班牙语"
        default: return code
        }
    }
}

enum EngineKind: String, CaseIterable, Identifiable {
    case apple, bing, baidu, llm
    var id: String { rawValue }

    func title(_ ui: String) -> String {
        switch self {
        case .apple: return L.t("设备端翻译（Apple 离线）", "On-device (Apple)", ui)
        case .bing: return L.t("必应翻译（免费免 Key）", "Bing (free, no key)", ui)
        case .baidu: return L.t("百度翻译", "Baidu Translate", ui)
        case .llm: return L.t("大模型（OpenAI 兼容）", "LLM (OpenAI compatible)", ui)
        }
    }
}

struct EngineSettings {
    var engine: String = "bing"
    var baiduAppId: String = ""
    var baiduKey: String = ""
    var llmBase: String = ""
    var llmKey: String = ""
    var llmModel: String = ""
    var source: String = "auto"
    var target: String = "zh-Hans"

    static func load() -> EngineSettings {
        let d = UserDefaults.standard
        var s = EngineSettings()
        if let v = d.string(forKey: "engine"), !v.isEmpty { s.engine = v }
        s.baiduAppId = d.string(forKey: "baiduAppId") ?? ""
        s.baiduKey = d.string(forKey: "baiduKey") ?? ""
        s.llmBase = d.string(forKey: "llmBase") ?? ""
        s.llmKey = d.string(forKey: "llmKey") ?? ""
        s.llmModel = d.string(forKey: "llmModel") ?? ""
        s.source = d.string(forKey: "sourceLang") ?? "auto"
        s.target = d.string(forKey: "targetLang") ?? "zh-Hans"
        return s
    }
}

struct HistoryItem: Codable, Identifiable {
    let id: String
    let from: String
    let to: String
    let original: String
    let translated: String
    let date: Double

    var dateValue: Date { Date(timeIntervalSince1970: date) }
}

enum HistoryStore {
    private static let key = "st_history"

    static func load() -> [HistoryItem] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let items = try? JSONDecoder().decode([HistoryItem].self, from: data) else {
            return []
        }
        return items
    }

    static func add(original: String, translated: String, from: String, to: String) {
        var items = load()
        items.removeAll { $0.original == original && $0.to == to }
        let item = HistoryItem(id: UUID().uuidString,
                               from: from,
                               to: to,
                               original: original,
                               translated: translated,
                               date: Date().timeIntervalSince1970)
        items.insert(item, at: 0)
        if items.count > 50 { items = Array(items.prefix(50)) }
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}