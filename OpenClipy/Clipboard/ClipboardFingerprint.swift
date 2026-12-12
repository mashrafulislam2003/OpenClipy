import CommonCrypto
import Foundation

enum ClipboardFingerprint {
    static func make(from snapshot: ClipboardSnapshotItem) -> String {
        var payload = Data()

        let sorted = snapshot.representations.sorted { $0.pasteboardType < $1.pasteboardType }
        for representation in sorted {
            payload.append(contentsOf: representation.pasteboardType.utf8)
            payload.append(0)
            payload.append(representation.data)
            payload.append(0)
        }

        return sha256Hex(payload)
    }

    private static func sha256Hex(_ data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { buffer in
            _ = CC_SHA256(buffer.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
