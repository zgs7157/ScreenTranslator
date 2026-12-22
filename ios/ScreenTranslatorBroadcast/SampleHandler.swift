import ReplayKit
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import Network
import UIKit

/// 屏幕广播上传扩展：接收系统投递的屏幕画面，压成 JPEG，经 127.0.0.1:47321 发给主 App
final class SampleHandler: RPBroadcastSampleHandler {
    private let sender = FrameSender()
    private var ciContext: CIContext?
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private var lastSent = Date.distantPast
    private let minInterval: TimeInterval = 0.30

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        sender.connect()
    }

    override func broadcastPaused() {}

    override func broadcastResumed() {}

    override func broadcastFinished() {
        sender.close()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        let now = Date()
        guard now.timeIntervalSince(lastSent) >= minInterval else { return }
        lastSent = now

        guard sender.isReady else {
            sender.connect()
            return
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        if ciContext == nil {
            ciContext = CIContext(options: [.cacheIntermediates: false])
        }
        guard let ctx = ciContext else { return }

        var ci = CIImage(cvPixelBuffer: pixelBuffer)
        let w = max(ci.extent.width, 1)
        let h = max(ci.extent.height, 1)
        let maxSide: CGFloat = 720
        let scale = min(1.0, maxSide / max(w, h))
        if scale < 1.0 {
            ci = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }
        guard let jpeg = ctx.jpegRepresentation(
            of: ci,
            colorSpace: colorSpace,
            options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.5]
        ) else { return }
        sender.send(jpeg)
    }
}

/// 简单的长度前缀 TCP 发送端（主 App 未启动时会自动重连）
final class FrameSender {
    private let queue = DispatchQueue(label: "st.broadcast.sender")
    private var conn: NWConnection?
    private(set) var isReady = false
    private var connecting = false

    func connect() {
        queue.async { [weak self] in
            guard let self, !self.isReady, !self.connecting else { return }
            self.connecting = true
            guard let port = NWEndpoint.Port(rawValue: 47321) else { return }
            let c = NWConnection(host: NWEndpoint.Host("127.0.0.1"), port: port, using: .tcp)
            self.conn = c
            c.stateUpdateHandler = { [weak self, weak c] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.isReady = true
                    self.connecting = false
                case .failed, .cancelled:
                    self.isReady = false
                    self.connecting = false
                    c?.cancel()
                    self.conn = nil
                case .waiting:
                    self.isReady = false
                    self.connecting = false
                    c?.cancel()
                    self.conn = nil
                default:
                    break
                }
            }
            c.start(queue: self.queue)
        }
    }

    func send(_ jpeg: Data) {
        queue.async { [weak self] in
            guard let self, self.isReady, let c = self.conn else { return }
            var len = UInt32(jpeg.count).bigEndian
            var packet = Data(bytes: &len, count: 4)
            packet.append(jpeg)
            c.send(content: packet, completion: .contentProcessed { _ in })
        }
    }

    func close() {
        queue.async { [weak self] in
            guard let self else { return }
            self.conn?.cancel()
            self.conn = nil
            self.isReady = false
            self.connecting = false
        }
    }
}