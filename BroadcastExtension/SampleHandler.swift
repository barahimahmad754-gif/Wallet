import ReplayKit
import CoreImage
import Network

/// يلتقط شاشة الجوال، يصغّرها ويعدّل اتجاهها، يرمّزها H.264 ويرسلها للتطبيق.
final class SampleHandler: RPBroadcastSampleHandler {
    private let queue = DispatchQueue(label: "mirati.broadcast")
    private let encoder = H264Encoder()
    private let ciContext = CIContext(options: [.cacheIntermediates: false])

    private var connection: NWConnection?
    private var connected = false
    private var pendingSends = 0
    private var quality: Quality = .balanced
    private var lastFrameTime: CFAbsoluteTime = 0

    private var pool: CVPixelBufferPool?
    private var poolSize: CGSize = .zero

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        encoder.onPacket = { [weak self] type, data in self?.send(type, data) }
        queue.async { self.connect() }
    }

    override func broadcastFinished() {
        queue.sync {
            connection?.cancel()
            connection = nil
            encoder.invalidate()
        }
    }

    // MARK: - الاتصال بالتطبيق

    private func connect() {
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback
        let conn = NWConnection(host: "127.0.0.1", port: Link.port, using: params)
        connection = conn
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn, conn === self.connection else { return }
            switch state {
            case .ready:
                self.connected = true
                self.pendingSends = 0
                self.encoder.requestKeyframe()
                Link.readLoop(conn) { [weak self] type, body in
                    self?.queue.async { self?.handleControl(type, body) }
                }
            case .failed, .waiting, .cancelled:
                self.connected = false
                conn.cancel()
                if case .cancelled = state, self.connection == nil { return }
                self.queue.asyncAfter(deadline: .now() + 1) { [weak self] in
                    guard let self, self.connection === conn else { return }
                    self.connect()
                }
            default:
                break
            }
        }
        conn.start(queue: queue)
    }

    private func handleControl(_ type: Packet, _ body: Data) {
        switch type {
        case .quality:
            if let raw = body.first, let q = Quality(rawValue: Int(raw)), q != quality {
                quality = q
                encoder.setQuality(q)
            }
        case .keyframe:
            encoder.requestKeyframe()
        default:
            break
        }
    }

    /// يُستدعى من خيط المُرمِّز، فننقله لطابورنا.
    private func send(_ type: Packet, _ data: Data) {
        queue.async { [weak self] in
            guard let self, self.connected, let connection = self.connection else { return }
            self.pendingSends += 1
            connection.send(content: Link.encode(type, data), completion: .contentProcessed { [weak self] _ in
                self?.queue.async { self?.pendingSends -= 1 }
            })
        }
    }

    // MARK: - الإطارات

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer,
                                      with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        queue.sync { self.process(sampleBuffer) }
    }

    private func process(_ sampleBuffer: CMSampleBuffer) {
        guard connected, let source = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastFrameTime >= 1.0 / Double(quality.fps) - 0.002 else { return }

        // الشبكة متأخرة: نتجاهل الإطار ونطلب إطاراً كاملاً بعدها حتى ما تخرب الصورة
        if pendingSends > 6 {
            encoder.requestKeyframe()
            return
        }
        lastFrameTime = now

        var image = CIImage(cvPixelBuffer: source)
        if let raw = CMGetAttachment(sampleBuffer, key: RPVideoSampleOrientationKey as CFString,
                                     attachmentModeOut: nil) as? NSNumber,
           let orientation = CGImagePropertyOrientation(rawValue: raw.uint32Value) {
            image = image.oriented(orientation)
        }
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX,
                                                        y: -image.extent.minY))

        let longest = max(image.extent.width, image.extent.height)
        let scale = min(1, quality.maxDimension / longest)
        // H.264 يحتاج أبعاد زوجية
        let target = CGSize(width: (floor(image.extent.width * scale / 2) * 2),
                            height: (floor(image.extent.height * scale / 2) * 2))
        image = image.transformed(by: CGAffineTransform(scaleX: target.width / image.extent.width,
                                                        y: target.height / image.extent.height))

        guard let output = makeBuffer(size: target) else { return }
        ciContext.render(image, to: output)
        encoder.encode(output, pts: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
    }

    private func makeBuffer(size: CGSize) -> CVPixelBuffer? {
        if pool == nil || poolSize != size {
            let attrs: [CFString: Any] = [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                kCVPixelBufferWidthKey: Int(size.width),
                kCVPixelBufferHeightKey: Int(size.height),
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
            ]
            var newPool: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, [kCVPixelBufferPoolMinimumBufferCountKey: 3] as CFDictionary,
                                    attrs as CFDictionary, &newPool)
            pool = newPool
            poolSize = size
        }
        guard let pool else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        return buffer
    }
}
