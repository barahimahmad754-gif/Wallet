import SwiftUI
import Network

/// الإعدادات والحالة المشتركة بين شاشة الجوال وشاشة كار بلاي (نفس العملية).
final class MirrorStore: ObservableObject {
    static let shared = MirrorStore()

    static let accents: [(name: String, color: UIColor)] = [
        ("أزرق", .systemBlue), ("أخضر", .systemGreen), ("ذهبي", UIColor(red: 0.85, green: 0.65, blue: 0.2, alpha: 1)),
        ("بنفسجي", .systemPurple), ("أحمر", .systemRed), ("تركوازي", .systemTeal),
    ]

    private let defaults = UserDefaults.standard

    @Published var quality: Quality {
        didSet { defaults.set(quality.rawValue, forKey: "quality"); receiver.sendQuality(quality) }
    }
    @Published var fillScreen: Bool { didSet { defaults.set(fillScreen, forKey: "fill") } }
    @Published var showControls: Bool { didSet { defaults.set(showControls, forKey: "controls") } }
    @Published var accentIndex: Int { didSet { defaults.set(accentIndex, forKey: "accent") } }
    @Published var paused = false
    @Published var connected = false

    var accent: UIColor { Self.accents[accentIndex % Self.accents.count].color }

    let receiver = StreamReceiver()

    private init() {
        quality = (defaults.object(forKey: "quality") as? Int).flatMap(Quality.init(rawValue:)) ?? .balanced
        fillScreen = defaults.bool(forKey: "fill")
        showControls = defaults.object(forKey: "controls") as? Bool ?? true
        accentIndex = defaults.integer(forKey: "accent")
        receiver.store = self
        receiver.start()
    }
}

/// يستقبل البث من إضافة التسجيل ويوزّعه على شاشة كار بلاي.
final class StreamReceiver {
    weak var store: MirrorStore?
    let renderer = VideoRenderer()

    private let queue = DispatchQueue(label: "mirati.receiver")
    private var listener: NWListener?
    private var connection: NWConnection?

    func start() {
        queue.async { self.listen() }
    }

    private func listen() {
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback
        params.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: params, on: Link.port) else {
            queue.asyncAfter(deadline: .now() + 2) { self.listen() }
            return
        }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        listener.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                listener.cancel()
                self?.queue.asyncAfter(deadline: .now() + 2) { self?.listen() }
            }
        }
        listener.start(queue: queue)
    }

    private func accept(_ conn: NWConnection) {
        connection?.cancel()
        connection = conn
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn, conn === self.connection else { return }
            switch state {
            case .ready:
                self.setConnected(true)
                if let q = self.store?.quality { self.sendQuality(q) }
            case .failed, .cancelled:
                self.connection = nil
                self.setConnected(false)
            default: break
            }
        }
        Link.readLoop(conn) { [weak self] type, body in self?.handle(type, body) }
        conn.start(queue: queue)
    }

    private func setConnected(_ value: Bool) {
        DispatchQueue.main.async { self.store?.connected = value }
        if !value { renderer.reset() }
    }

    private func handle(_ type: Packet, _ body: Data) {
        switch type {
        case .sps: renderer.sps = body
        case .pps: renderer.pps = body
        case .frame:
            if !renderer.enqueue(body) { requestKeyframe() }
        default: break
        }
    }

    func sendQuality(_ q: Quality) {
        queue.async {
            self.connection?.send(content: Link.encode(.quality, Data([UInt8(q.rawValue)])),
                                  completion: .idempotent)
        }
    }

    func requestKeyframe() {
        queue.async {
            self.connection?.send(content: Link.encode(.keyframe, Data()), completion: .idempotent)
        }
    }
}
