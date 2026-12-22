import Foundation

/// 极简中英双语辅助：界面语言偏好 "auto" / "zh" / "en"
enum L {
    static func code(_ pref: String) -> String {
        if pref == "zh" || pref == "en" { return pref }
        let sys = Locale.preferredLanguages.first ?? "en"
        return sys.hasPrefix("zh") ? "zh" : "en"
    }

    static func t(_ zh: String, _ en: String, _ pref: String) -> String {
        code(pref) == "zh" ? zh : en
    }
}