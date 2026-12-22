import SwiftUI
import ReplayKit

/// 全局持有 RPSystemBroadcastPickerView，便于从按钮 / URL Scheme 触发系统广播选择器
final class BroadcastPickerController {
    static let shared = BroadcastPickerController()
    static let extensionBundleId = "com.zgs7157.screentranslator.broadcast"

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