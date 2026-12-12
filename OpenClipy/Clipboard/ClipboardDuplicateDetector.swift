import Foundation

protocol ClipboardDuplicateDetecting: AnyObject {
    func isDuplicate(_ fingerprint: String) -> Bool
    func record(_ fingerprint: String)
}

final class RecentClipboardDuplicateDetector: ClipboardDuplicateDetecting {
    private let capacity: Int
    private var fingerprints: [String] = []

    init(capacity: Int = 1) {
        self.capacity = max(1, capacity)
    }

    func isDuplicate(_ fingerprint: String) -> Bool {
        fingerprints.contains(fingerprint)
    }

    func record(_ fingerprint: String) {
        fingerprints.removeAll { $0 == fingerprint }
        fingerprints.insert(fingerprint, at: 0)

        if fingerprints.count > capacity {
            fingerprints.removeLast(fingerprints.count - capacity)
        }
    }
}
