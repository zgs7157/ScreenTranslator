import Foundation
import Network

/// 主 App 端：监听 127.0.0.1:47321，接收屏幕广播扩展发来的 JPEG 帧（4 字节长度前缀）
final class FrameReceiver {
    static let port: UInt16 = 47321

    var onFrame: ((Data) -> Void)?
    var onState: ((String) -> Void)?

    private let queue = DispatchQueue(label: "st.live.receiver")
    private let port: UInt16
    private var listener: NWListener?
    private var conns: [ObjectIdentifier: NWConnection] = [:]
    private var buffers: [ObjectIdentifier: Data] = [:]
    private var running = false

    init(port: UInt16 = FrameReceiver.port) {
        self.port = port
    }

    func start() {
        queue.async { [weak self] in
            guard let self, !self.running else { return }
            self.running = true
            do {
                let params = NWParameters.tcp
                params.allowLocalEndpointReuse = true
                guard let nwPort = NWEndpoint.Port(rawValue: self.port) else { return }
                let l = try NWListener(using: params, on: nwPort)
                l.newConnectionHandler = { [weak self] c in
                    self?.accept(c)
                }
                l.stateUpdateHandler = { [weak self] state in
                    switch state {
                    case .ready:
                        self?.onState?("监听 \(self?.port ?? 0) 端口")
                    case .failed(let err):
                        self?.onState?("接收端启动失败：\(err.localizedDescription)")
                        self?.running = false
                        self?.listener?.cancel()
                        self?.listener = nil
                    default:
                        break
                    }
                }
                self.listener = l
                l.start(queue: self.queue)
            } catch {
                self.running = false
                self.onState?("接收端启动失败：\(error.localizedDescription)")
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.listener?.cancel()
            self.listener = nil
            self.conns.values.forEach { $0.cancel() }
            self.conns.removeAll()
            self.buffers.removeAll()
            self.running = false
        }
    }

    private func accept(_ c: NWConnection) {
        let id = ObjectIdentifier(c)
        conns[id] = c
        buffers[id] = Data()
        c.start(queue: queue)
        receive(on: c, id: id)
    }

    private func receive(on c: NWConnection, id: ObjectIdentifier) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 262144) { [weak self] data, _, isDone, _ in
            self?.handle(data: data, isDone: isDone, id: id, conn: c)
        }
    }

    private func handle(data: Data?, isDone: Bool, id: ObjectIdentifier, conn c: NWConnection) {
        if let data = data, data.isEmpty == false {
            var buf = buffers[id] ?? Data()
            buf.append(data)
            while buf.count >= 4 {
                let s = buf.startIndex
                let b0 = Int(buf[s])
                let b1 = Int(buf[s + 1])
                let b2 = Int(buf[s + 2])
                let b3 = Int(buf[s + 3])
                let len = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
                if len <= 0 || len > 8_000_000 {
                    buf.removeAll()
                    break
                }
                if buf.count < 4 + len {
                    break
                }
                let frame = buf.subdata(in: (s + 4)..<(s + 4 + len))
                buf.removeFirst(4 + len)
                onFrame?(frame)
            }
            buffers[id] = buf
        }
        var closed = false
        switch c.state {
        case .failed, .cancelled:
            closed = true
        default:
            closed = false
        }
        if isDone || closed {
            conns[id] = nil
            buffers[id] = nil
            return
        }
        receive(on: c, id: id)
    }
}