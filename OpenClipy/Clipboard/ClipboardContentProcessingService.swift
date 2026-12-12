import Foundation

final class ClipboardContentProcessingService {
    private let processor: ClipboardProcessing
    private let duplicateDetector: ClipboardDuplicateDetecting

    init(
        processor: ClipboardProcessing = ClipboardContentProcessor(),
        duplicateDetector: ClipboardDuplicateDetecting = RecentClipboardDuplicateDetector()
    ) {
        self.processor = processor
        self.duplicateDetector = duplicateDetector
    }

    func process(_ snapshot: ClipboardSnapshotItem) -> ClipboardProcessingOutcome {
        guard !snapshot.isEmpty else {
            return .empty
        }

        let fingerprint = ClipboardFingerprint.make(from: snapshot)
        guard !duplicateDetector.isDuplicate(fingerprint) else {
            return .duplicate
        }

        duplicateDetector.record(fingerprint)
        return .processed(processor.process(snapshot))
    }
}
