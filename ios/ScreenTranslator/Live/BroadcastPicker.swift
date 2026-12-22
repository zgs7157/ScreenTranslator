import SwiftUI
import ReplayKit

/// 全局持有 RPSystemBroadcastPickerView，便于从按钮 / URL Scheme 触发系统广播选择器
final class BroadcastPickerController {
    static let shared = BroadcastPickerController()

    /// 屏幕广播扩展的真实 Bundle ID。
    /// 未签名包里是 com.zgs7157.screentranslator.broadcast；但 Sideloadly 等重签名工具会往主包 ID
    /// 追加 Team 后缀（com.zgs7157.screentranslator.XXXXXXXX.broadcast），写死会导致系统找不到我们的扩展。
    /// 这里直接从内嵌的 PlugIns/*.appex 读取，读不到再退回「主包 ID + .broadcast」。
    static let extensionBundleId: String = {
        if let plugIns = Bundle.main.builtInPlugInsURL,
           let items = try? FileManager.default.contentsOfDirectory(at: plugIns, includingPropertiesForKeys: nil) {
            for item in items where item.pathExtension.lowercased() == "appex" {
                let plist = item.appendingPathComponent("Info.plist")
                if let info = NSDictionary(contentsOf: plist) as? [String: Any],
                   let ext = info["NSExtension"] as? [String: Any],
                   let point = ext["NSExtensionPointIdentifier"] as? String,
                   point.hasPrefix("com.apple.broadcast-services"),
                   let bid = info["CFBundleIdentifier"] as? String, !bid.isEmpty {
                    return bid
                }
            }
        }
        if let main = Bundle.main.bundleIdentifier, !main.isEmpty {
            return main + ".broadcast"
        }
        return "com.zgs7157.screentranslator.broadcast"
    }()

    weak var picker: RPSystemBroadcastPickerView?

    func trigger() {
        guard let picker else { return }
        if let b = picker.findButton() {
            b.sendActions(for: .touchUpInside)
        }
    }
}

extension UIView {
    func findButton() -> UIButton? {
        if let b = self as? UIButton { return b }
        for s in subviews {
            if let b = s.findButton() { return b }
        }
        return nil
    }
}

/// 嵌入在界面里的系统广播按钮（隐藏成 1x1，由我们自己的大按钮触发）
struct BroadcastPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let v = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        v.preferredExtension = BroadcastPickerController.extensionBundleId
        v.showsMicrophoneButton = false
        BroadcastPickerController.shared.picker = v
        return v
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        BroadcastPickerController.shared.picker = uiView
    }
}