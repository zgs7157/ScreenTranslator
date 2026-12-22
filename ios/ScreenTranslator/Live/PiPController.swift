import Foundation
import AVKit
import AVFoundation
import UIKit
import CoreVideo
import CoreMedia

/// 画中画浮窗：用 AVSampleBufferDisplayLayer 渲染译文画面，并在后台持续刷新
final class PiPController: NSObject, ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var lastError = ""
    let supported = AVPictureInPictureController.isPictureInPictureSupported()

    private let layer = AVSampleBufferDisplayLayer()
    private var pip: AVPictureInPictureController?
    private var silentPlayer: AVAudioPlayer?
    private var host: UIView?
    private let frameSize = CGSize(width: 720, height: 405)
    private var formatDesc: CMVideoFormatDescription?
    private let renderQueue = DispatchQueue(label: "st.pip.render")
    private var currentText: String = "ScreenTranslator"
    private var startedOnce = false

    override init() {
        super.init()
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = UIColor(red: 0.031, green: 0.063, blue: 0.122, alpha: 1).cgColor
    }

    // MARK: - 对外接口

    func start() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard self.supported else {
                self.lastError = "此设备不支持画中画"
                return
            }
            if self.pip == nil {
                self.attachToWindow()
                self.startAudio()
                self.renderQueue.sync {
                    self.lastError = ""
                    self.setupTimebase()
                    self.render(self.currentText)
                }
                let source = AVPictureInPictureController.ContentSource(
                    sampleBufferDisplayLayer: self.layer,
                    playbackDelegate: self
                )
                let c = AVPictureInPictureController(contentSource: source)
                c.delegate = self
                c.canStartPictureInPictureAutomaticallyFromInline = true
                self.pip = c
            }
            if self.pip?.isPictureInPictureActive == true { return }
            self.startedOnce = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.pip?.startPictureInPicture()
            }
        }
    }

    func stop() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pip?.stopPictureInPicture()
        }
    }

    /// 更新画中画里显示的译文
    func update(text: String) {
        renderQueue.async { [weak self] in
            guard let self else { return }
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, clean != self.currentText else { return }
            self.currentText = clean
            self.render(clean)
        }
    }

    // MARK: - 音频保活（画中画 + 后台运行需要活跃的 playback 音频会话）

    private func startAudio() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        try? s.setActive(true)
        if silentPlayer == nil {
            silentPlayer = makeSilentPlayer()
            silentPlayer?.numberOfLoops = -1
            silentPlayer?.volume = 0
        }
        silentPlayer?.play()
    }

    private func makeSilentPlayer() -> AVAudioPlayer? {
        let sampleRate: UInt32 = 8000
        let samples: UInt32 = 4000
        let dataSize: UInt32 = samples * 2
        var d = Data()
        d.append("RIFF".data(using: .ascii) ?? Data())
        d.append(le32(36 + dataSize))
        d.append("WAVEfmt ".data(using: .ascii) ?? Data())
        d.append(le32(16))
        d.append(le16(1))
        d.append(le16(1))
        d.append(le32(sampleRate))
        d.append(le32(sampleRate * 2))
        d.append(le16(2))
        d.append(le16(16))
        d.append("data".data(using: .ascii) ?? Data())
        d.append(le32(dataSize))
        d.append(Data(count: Int(dataSize)))
        return try? AVAudioPlayer(data: d)
    }

    private func le16(_ v: UInt16) -> Data {
        var x = v.littleEndian
        return Data(bytes: &x, count: 2)
    }

    private func le32(_ v: UInt32) -> Data {
        var x = v.littleEndian
        return Data(bytes: &x, count: 4)
    }

    /// AVSampleBufferDisplayLayer 需要设置 controlTimebase 并让时间流动，画中画才会持续显示新帧
    private func setupTimebase() {
        if let existing = layer.controlTimebase {
            CMTimebaseSetTime(existing, time: CMTime.zero)
            CMTimebaseSetRate(existing, rate: 1.0)
            return
        }
        var tb: CMTimebase?
        if CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault,
                                           sourceClock: CMClockGetHostTimeClock(),
                                           timebaseOut: &tb) == noErr, let tb {
            layer.controlTimebase = tb
            CMTimebaseSetTime(tb, time: CMTime.zero)
            CMTimebaseSetRate(tb, rate: 1.0)
        }
    }

    // MARK: - 挂载图层

    private func attachToWindow() {
        if host != nil { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        guard let win = scene?.windows.first(where: { $0.isKeyWindow }) ?? scene?.windows.first else { return }
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        v.alpha = 0.02
        v.clipsToBounds = true
        layer.frame = v.bounds
        v.layer.addSublayer(layer)
        win.addSubview(v)
        host = v
    }

    // MARK: - 渲染译文到像素缓冲

    private func render(_ text: String) {
        let image = drawCard(text)
        guard let cg = image.cgImage else { return }
        guard let pb = makePixelBuffer() else { return }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb),
                                  width: Int(frameSize.width),
                                  height: Int(frameSize.height),
                                  bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        ctx.translateBy(x: 0, y: frameSize.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(cg, in: CGRect(origin: .zero, size: frameSize))
        enqueue(pb)
    }

    private func drawCard(_ text: String) -> UIImage {
        let size = frameSize
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        let shown = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "…" : text
        return UIGraphicsImageRenderer(size: size, format: fmt).image { rc in
            let c = rc.cgContext
            let bg = UIColor(red: 0.031, green: 0.063, blue: 0.122, alpha: 1)
            bg.setFill()
            c.fill(CGRect(origin: .zero, size: size))
            // 细边
            UIColor(red: 0.118, green: 0.227, blue: 0.373, alpha: 1).setStroke()
            c.setLineWidth(2)
            c.stroke(CGRect(x: 1, y: 1, width: size.width - 2, height: size.height - 2))
            // 左侧青色竖条
            UIColor(red: 0.353, green: 0.820, blue: 1.0, alpha: 1).setFill()
            c.fill(CGRect(x: 22, y: 48, width: 6, height: size.height - 96))

            let n = shown.count
            let fontSize: CGFloat
            if n > 150 { fontSize = 20 }
            else if n > 90 { fontSize = 25 }
            else if n > 45 { fontSize = 31 }
            else if n > 18 { fontSize = 38 }
            else { fontSize = 48 }

            let para = NSMutableParagraphStyle()
            para.lineBreakMode = .byTruncatingTail
            para.lineSpacing = 4
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .semibold),
                .foregroundColor: UIColor(red: 0.902, green: 0.945, blue: 1.0, alpha: 1),
                .paragraphStyle: para
            ]
            let rect = CGRect(x: 44, y: 28, width: size.width - 76, height: size.height - 56)
            (shown as NSString).draw(with: rect,
                                     options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                     attributes: attrs,
                                     context: nil)
        }
    }

    private func makePixelBuffer() -> CVPixelBuffer? {
        var pb: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
        ]
        CVPixelBufferCreate(kCFAllocatorDefault,
                            Int(frameSize.width),
                            Int(frameSize.height),
                            kCVPixelFormatType_32BGRA,
                            attrs as CFDictionary,
                            &pb)
        return pb
    }

    private func enqueue(_ pb: CVPixelBuffer) {
        var fmt = formatDesc
        if fmt == nil {
            var created: CMVideoFormatDescription?
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault,
                                                         imageBuffer: pb,
                                                         formatDescriptionOut: &created)
            fmt = created
            formatDesc = created
        }
        guard let fd = fmt else { return }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                        presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault,
                                                 imageBuffer: pb,
                                                 formatDescription: fd,
                                                 sampleTiming: &timing,
                                                 sampleBufferOut: &sample)
        guard let sb = sample else { return }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        if #available(iOS 17.0, *) {
            layer.sampleBufferRenderer.enqueue(sb)
            if layer.sampleBufferRenderer.status == .failed {
                layer.sampleBufferRenderer.flush(removingDisplayedImage: false, completionHandler: nil)
            }
        } else {
            layer.enqueue(sb)
            if layer.status == .failed {
                layer.flush()
            }
        }
    }
}

// MARK: - AVPictureInPictureControllerDelegate

extension PiPController: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isActive = true
            self.lastError = ""
        }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isActive = false
        }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        DispatchQueue.main.async {
            self.isActive = false
            self.lastError = "画中画启动失败：\(error.localizedDescription)"
        }
    }

    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
    }
}

// MARK: - AVPictureInPictureSampleBufferPlaybackDelegate

extension PiPController: AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {}

    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        return false
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}