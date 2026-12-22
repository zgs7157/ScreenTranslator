import Foundation
import CryptoKit

struct TranslatorError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// 翻译引擎：必应（免费免 Key）/ 百度通用 / OpenAI 兼容大模型
final class Translator {
    static let shared = Translator()

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 40
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        ]
        return URLSession(configuration: cfg)
    }()

    private var bingToken: (ig: String, iid: String, key: String, token: String, host: String, ts: Double)?
    private let lock = NSLock()

    private static let bingLangs: [String: String] = [
        "zh-Hans": "zh-Hans", "en": "en", "ja": "ja", "ko": "ko",
        "fr": "fr", "de": "de", "ru": "ru", "es": "es"
    ]

    private static let baiduLangs: [String: String] = [
        "zh-Hans": "zh", "en": "en", "ja": "jp", "ko": "kor",
        "fr": "fra", "de": "de", "ru": "ru", "es": "spa"
    ]

    // MARK: - 统一入口

    func translate(_ text: String, from: String, to: String, settings: EngineSettings) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        switch settings.engine {
        case "baidu":
            return try await baidu(trimmed, from: from, to: to,
                                   appid: settings.baiduAppId, key: settings.baiduKey)
        case "llm":
            return try await llm(trimmed, from: from, to: to, settings: settings)
        default:
            return try await bing(trimmed, from: from, to: to)
        }
    }

    // MARK: - 必应

    private func regexGroup(_ pattern: String, in text: String, index: Int = 1) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > index else { return nil }
        let r = m.range(at: index)
        guard r.location != NSNotFound else { return nil }
        return ns.substring(with: r)
    }

    private func bingRefresh() async throws -> (ig: String, iid: String, key: String, token: String, host: String) {
        var lastMessage = "初始化失败"
        for host in ["https://cn.bing.com", "https://www.bing.com"] {
            guard let url = URL(string: host + "/translator") else { continue }
            do {
                var req = URLRequest(url: url)
                req.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
                req.setValue(host + "/translator", forHTTPHeaderField: "Referer")
                let (data, _) = try await session.data(for: req)
                let html = String(data: data, encoding: .utf8) ?? ""
                if let ig = regexGroup(#"IG:"([0-9A-F]+)""#, in: html),
                   let iid = regexGroup(#"data-iid="([^"]+)""#, in: html),
                   let key = regexGroup(#"params_AbusePreventionHelper\s*=\s*\[\s*(\d+)\s*,\s*"([^"]+)"\s*,\s*(\d+)\s*\]"#, in: html, index: 1),
                   let token = regexGroup(#"params_AbusePreventionHelper\s*=\s*\[\s*(\d+)\s*,\s*"([^"]+)"\s*,\s*(\d+)\s*\]"#, in: html, index: 2) {
                    return (ig, iid, key, token, host)
                }
                lastMessage = "页面解析失败"
            } catch {
                lastMessage = error.localizedDescription
            }
        }
        throw TranslatorError("必应翻译初始化失败：\(lastMessage)")
    }

    private func bing(_ text: String, from: String, to: String) async throws -> String {
        let toCode = Translator.bingLangs[to] ?? to
        let fromCode = from == "auto" ? "auto-detect" : (Translator.bingLangs[from] ?? from)

        lock.lock()
        var tok = bingToken
        lock.unlock()

        if tok == nil || Date().timeIntervalSince1970 - (tok?.ts ?? 0) > 600 {
            let t = try await bingRefresh()
            let fresh = (ig: t.ig, iid: t.iid, key: t.key, token: t.token, host: t.host, ts: Date().timeIntervalSince1970)
            lock.lock()
            bingToken = fresh
            lock.unlock()
            tok = fresh
        }
        guard let token = tok else { throw TranslatorError("必应翻译初始化失败") }

        for attempt in 0..<2 {
            var current = token
            if attempt > 0 {
                let t = try await bingRefresh()
                let fresh = (ig: t.ig, iid: t.iid, key: t.key, token: t.token, host: t.host, ts: Date().timeIntervalSince1970)
                lock.lock()
                bingToken = fresh
                lock.unlock()
                current = fresh
            }
            guard let url = URL(string: "\(current.host)/ttranslatev3?isVertical=1&&IG=\(current.ig)&IID=\(current.iid)") else { continue }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.setValue("\(current.host)/translator", forHTTPHeaderField: "Referer")
            let body = "fromLang=\(enc(fromCode))&to=\(enc(toCode))&text=\(enc(text))&token=\(enc(current.token))&key=\(enc(current.key))"
            req.httpBody = body.data(using: .utf8)
            do {
                let (data, _) = try await session.data(for: req)
                if let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                   let first = arr.first,
                   let trs = first["translations"] as? [[String: Any]],
                   let out = trs.first?["text"] as? String {
                    return out
                }
            } catch {
                if attempt == 1 {
                    throw TranslatorError("必应翻译失败：\(error.localizedDescription)")
                }
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        throw TranslatorError("必应翻译失败，请稍后重试或切换引擎")
    }

    // MARK: - 百度

    private func baidu(_ text: String, from: String, to: String, appid: String, key: String) async throws -> String {
        let appid = appid.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !appid.isEmpty, !key.isEmpty else {
            throw TranslatorError("没有填写百度翻译 AppID / 密钥，请到“设置”里填写")
        }
        guard let url = URL(string: "https://fanyi-api.baidu.com/api/trans/vip/translate") else {
            throw TranslatorError("百度翻译地址无效")
        }
        let salt = String(Int.random(in: 32768...65536))
        let fromCode = from == "auto" ? "auto" : (Translator.baiduLangs[from] ?? from)
        let toCode = Translator.baiduLangs[to] ?? to
        let sign = md5Hex(appid + text + salt + key)

        let pairs: [(String, String)] = [
            ("from", fromCode), ("to", toCode), ("appid", appid),
            ("salt", salt), ("q", text), ("sign", sign)
        ]
        let body = pairs.map { "\($0.0)=\(enc($0.1))" }.joined(separator: "&")

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = body.data(using: .utf8)

        let (data, _) = try await session.data(for: req)
        guard let js = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TranslatorError("百度翻译返回格式异常")
        }
        if let code = js["error_code"] as? String {
            let hints: [String: String] = [
                "52001": "请求超时，重试即可", "52003": "AppID 或密钥不对",
                "54001": "签名错误，检查密钥", "54003": "调用太频繁（QPS 超限）",
                "54004": "账户余额/免费额度不足", "58002": "服务已关闭，去控制台开启"
            ]
            throw TranslatorError("百度翻译错误 \(code)：\(hints[code] ?? (js["error_msg"] as? String ?? ""))")
        }
        if let code = js["error_code"] as? Int {
            throw TranslatorError("百度翻译错误 \(code)：\(js["error_msg"] as? String ?? "")")
        }
        guard let items = js["trans_result"] as? [[String: Any]] else {
            throw TranslatorError("百度翻译返回为空")
        }
        let out = items.compactMap { $0["dst"] as? String }.joined(separator: "\n")
        if out.isEmpty { throw TranslatorError("百度翻译返回为空") }
        return out
    }

    // MARK: - 大模型

    private func llm(_ text: String, from: String, to: String, settings: EngineSettings) async throws -> String {
        var base = settings.llmBase.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty, let url = URL(string: base + "/chat/completions") else {
            throw TranslatorError("没有填写大模型接口地址（如 https://api.deepseek.com/v1）")
        }
        let model = settings.llmModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = model.isEmpty ? "glm-4-flash" : model
        let prompt = "你是专业的翻译引擎。把下面的内容翻译成\(Langs.promptName(to))。只输出译文，不要解释、不要加引号、保持原有换行。\n\n" + text
        let body: [String: Any] = [
            "model": modelName,
            "temperature": 0.2,
            "stream": false,
            "messages": [
                ["role": "system", "content": "你是精准的机器翻译引擎，只输出译文。"],
                ["role": "user", "content": prompt]
            ]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let apiKey = settings.llmKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])

        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            let msg = String(data: data, encoding: .utf8) ?? ""
            throw TranslatorError("大模型接口错误 HTTP \(http.statusCode)：\(String(msg.prefix(160)))")
        }
        guard let js = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = js["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw TranslatorError("大模型返回格式异常")
        }
        let out = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.isEmpty { throw TranslatorError("大模型返回为空") }
        return out
    }

    // MARK: - 工具

    private func enc(_ s: String) -> String {
        var cs = CharacterSet.alphanumerics
        cs.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: cs) ?? s
    }

    private func md5Hex(_ s: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(s.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}