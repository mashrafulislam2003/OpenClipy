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

        return ContentHasher.sha256Hex(payload)
    }
}
