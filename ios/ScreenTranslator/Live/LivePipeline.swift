import Foundation
import UIKit

/// 实时链路总控：收帧 → Vision OCR → 翻译 → 画中画浮窗
final class LivePipeline: ObservableObject {
    static let shared = LivePipeline()

    @Published var receiverRunning = false
    @Published var frameCount = 0
    @Published var lastFrameAt: Date?
    @Published var original = ""
    @Published var translated = ""
    @Published var status = ""
    @Published var lastError = ""

    let pip = PiPController()

    private var receiver: FrameReceiver?
    private let workQueue = DispatchQueue(label: "st.live.work")
    private var processing = false
    private var lastDoneText = ""
    private var cache: [String: String] = [:]

    private init() {}

    // MARK: - 接收

    func startReceiver() {
        if receiver != nil { return }
        let r = FrameReceiver()
        r.onFrame = { [weak self] data in
            self?.enqueueFrame(data)
        }
        r.onState = { [weak self] s in
            DispatchQueue.main.async { self?.status = s }
        }
        receiver = r
        r.start()
        receiverRunning = true
        lastError = ""
        status = "等待屏幕广播…"
    }

    func stopReceiver() {
        receiver?.stop()
        receiver = nil
        receiverRunning = false
        status = "已停止接收"
    }

    func resetState() {
        cache.removeAll()
        lastDoneText = ""
    }

    /// URL Scheme / 快捷指令 触发的一键启动：监听 + 画中画 + 拉起系统广播选择器
    func startAll(triggerBroadcast: Bool) {
        startReceiver()
        pip.start()
        guard triggerBroadcast else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            BroadcastPickerController.shared.trigger()
        }
    }

    // MARK: - 逐帧处理

    private func enqueueFrame(_ data: Data) {
        workQueue.async { [weak self] in
            guard let self else { return }
            if self.processing { return }
            self.processing = true
            DispatchQueue.main.async {
                self.frameCount += 1
                self.lastFrameAt = Date()
                if self.status.hasPrefix("等待") {
                    self.status = "正在实时翻译"
                }
            }
            Task.detached(priority: .userInitiated) { [weak self] in
                guard let self else { return }
                await self.process(jpeg: data)
                self.processing = false
            }
        }
    }

    private func process(jpeg: Data) async {
        guard let image = UIImage(data: jpeg) else { return }
        let lines = await OCRService.recognize(in: image)
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if text == lastDoneText { return }

        let settings = EngineSettings.load()
        if let hit = cache[text] {
            lastDoneText = text
            publish(translated: hit, original: text)
            return
        }
        do {
            let out = try await translateText(text, settings: settings)
            guard !out.isEmpty else { return }
            cache[text] = out
            if cache.count > 300 { cache.removeAll() }
            lastDoneText = text
            publish(translated: out, original: text)
        } catch {
            lastDoneText = text
            await MainActor.run {
                self.lastError = error.localizedDescription
                self.status = "翻译失败"
            }
        }
    }

    private func publish(translated: String, original: String) {
        DispatchQueue.main.async {
            self.original = original
            self.translated = translated
            self.lastError = ""
            self.status = "正在实时翻译"
        }
        pip.update(text: translated)
    }

    // MARK: - 翻译入口（实时 / 手动共用）

    func translateOnce(_ text: String) async throws -> String {
        let settings = EngineSettings.load()
        return try await translateText(text, settings: settings)
    }

    private func translateText(_ text: String, settings: EngineSettings) async throws -> String {
        if settings.engine == "apple" {
            if #available(iOS 18.0, *) {
                return try await AppleTranslate.shared.translate(text, from: settings.source, to: settings.target)
            }
            throw TranslatorError("设备端翻译需要 iOS 18 及以上")
        }
        return try await Translator.shared.translate(text, from: settings.source, to: settings.target, settings: settings)
    }
}