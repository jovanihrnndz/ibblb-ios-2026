#if DEBUG && canImport(UIKit)
import Foundation
import CommonCrypto

enum WebSocketFramer {

    static func acceptKey(for clientKey: String) -> String {
        let combined = clientKey + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        let data = Data(combined.utf8)
        _ = data.withUnsafeBytes { CC_SHA1($0.baseAddress, CC_LONG(data.count), &digest) }
        return Data(digest).base64EncodedString()
    }

    static func encodeText(_ text: String) -> Data {
        encode(opcode: 0x01, payload: Data(text.utf8))
    }

    static func encodePong(_ payload: Data) -> Data {
        encode(opcode: 0x0A, payload: payload)
    }

    static func encodeClose() -> Data {
        encode(opcode: 0x08, payload: Data())
    }

    private static func encode(opcode: UInt8, payload: Data) -> Data {
        var frame = Data()
        frame.append(0x80 | opcode)
        let len = payload.count
        if len < 126 {
            frame.append(UInt8(len))
        } else if len < 65536 {
            frame.append(126)
            frame.append(UInt8((len >> 8) & 0xFF))
            frame.append(UInt8(len & 0xFF))
        } else {
            frame.append(127)
            for shift in stride(from: 56, through: 0, by: -8) {
                frame.append(UInt8((len >> shift) & 0xFF))
            }
        }
        frame.append(contentsOf: payload)
        return frame
    }

    struct Frame {
        let opcode: UInt8
        let payload: Data
        let bytesConsumed: Int
    }

    static func decode(_ buffer: Data) -> Frame? {
        guard buffer.count >= 2 else { return nil }
        let b = [UInt8](buffer)
        let opcode = b[0] & 0x0F
        let masked = (b[1] & 0x80) != 0
        var payloadLen = Int(b[1] & 0x7F)
        var headerLen = 2

        if payloadLen == 126 {
            guard b.count >= 4 else { return nil }
            payloadLen = Int(b[2]) << 8 | Int(b[3])
            headerLen = 4
        } else if payloadLen == 127 {
            guard b.count >= 10 else { return nil }
            payloadLen = 0
            for i in 2..<10 { payloadLen = (payloadLen << 8) | Int(b[i]) }
            headerLen = 10
        }

        let maskLen = masked ? 4 : 0
        let totalLen = headerLen + maskLen + payloadLen
        guard buffer.count >= totalLen else { return nil }

        var payload = Data(b[(headerLen + maskLen)..<totalLen])
        if masked {
            let mask = [UInt8](b[headerLen..<headerLen + 4])
            for i in 0..<payload.count { payload[i] ^= mask[i % 4] }
        }

        return Frame(opcode: opcode, payload: payload, bytesConsumed: totalLen)
    }
}
#endif
