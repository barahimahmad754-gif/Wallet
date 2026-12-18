import Foundation
import Network

/// بروتوكول بسيط بين إضافة البث (المُرسِل) والتطبيق (المُستقبِل) على 127.0.0.1.
/// كل رسالة: [نوع 1 بايت][طول 4 بايت big-endian][البيانات]
enum Packet: UInt8 {
    case sps = 1        // إضافة ← تطبيق
    case pps = 2        // إضافة ← تطبيق
    case frame = 3      // إضافة ← تطبيق (AVCC)
    case quality = 10   // تطبيق ← إضافة (بايت واحد = Quality.rawValue)
    case keyframe = 11  // تطبيق ← إضافة (طلب إطار كامل)
}

enum Link {
    static let port: NWEndpoint.Port = 47_800

    static func encode(_ type: Packet, _ payload: Data) -> Data {
        var out = Data(capacity: payload.count + 5)
        out.append(type.rawValue)
        var len = UInt32(payload.count).bigEndian
        withUnsafeBytes(of: &len) { out.append(contentsOf: $0) }
        out.append(payload)
        return out
    }

    /// يقرأ الرسائل واحدة واحدة إلى أن ينقطع الاتصال.
    static func readLoop(_ connection: NWConnection,
                         onPacket: @escaping (Packet, Data) -> Void) {
        connection.receive(minimumIncompleteLength: 5, maximumLength: 5) { header, _, _, error in
            guard error == nil, let header, header.count == 5 else { return }
            let bytes = [UInt8](header)
            let length = Int(UInt32(bytes[1]) << 24 | UInt32(bytes[2]) << 16
                             | UInt32(bytes[3]) << 8 | UInt32(bytes[4]))
            let type = Packet(rawValue: bytes[0])
            guard length > 0 else {
                if let type { onPacket(type, Data()) }
                readLoop(connection, onPacket: onPacket)
                return
            }
            connection.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, _, error in
                guard error == nil, let body, body.count == length else { return }
                if let type { onPacket(type, body) }
                readLoop(connection, onPacket: onPacket)
            }
        }
    }
}

enum Quality: Int, CaseIterable {
    case smooth = 0, balanced = 1, sharp = 2

    var title: String {
        switch self {
        case .smooth: return "سلس"
        case .balanced: return "متوازن"
        case .sharp: return "عالي الوضوح"
        }
    }
    /// أقصى طول للضلع الأطول بالبكسل
    var maxDimension: CGFloat {
        switch self {
        case .smooth: return 960
        case .balanced: return 1280
        case .sharp: return 1920
        }
    }
    var bitrate: Int {
        switch self {
        case .smooth: return 2_500_000
        case .balanced: return 5_000_000
        case .sharp: return 10_000_000
        }
    }
    var fps: Int { self == .sharp ? 30 : 60 }

    var next: Quality { Quality(rawValue: (rawValue + 1) % Quality.allCases.count)! }
}
