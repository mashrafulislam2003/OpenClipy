import Foundation

struct ClipboardSnapshotRepresentation: Equatable {
    let pasteboardType: String
    let data: Data

    init(pasteboardType: String, data: Data) {
        self.pasteboardType = pasteboardType
        self.data = data
    }
}

struct ClipboardSnapshotItem: Equatable {
    let representations: [ClipboardSnapshotRepresentation]
    let source: ClipboardSource

    init(representations: [ClipboardSnapshotRepresentation], source: ClipboardSource = .unknown) {
        self.representations = representations
        self.source = source
    }

    var isEmpty: Bool {
        representations.isEmpty
    }
}

protocol ClipboardReading {
    func currentChangeCount() -> Int
    func readItem() throws -> ClipboardSnapshotItem?
}

protocol ClipboardWriting {
    func write(representations: [ClipboardSnapshotRepresentation]) throws
}

enum ClipboardMonitoringState: String, Equatable {
    case stopped
    case running
    case paused
}

protocol ClipboardMonitoringDelegate: AnyObject {
    func clipboardMonitor(_ monitor: ClipboardMonitoring, didCapture item: ClipboardSnapshotItem)
    func clipboardMonitor(_ monitor: ClipboardMonitoring, didFailWith error: AppError)
}

extension ClipboardMonitoringDelegate {
    func clipboardMonitor(_ monitor: ClipboardMonitoring, didFailWith error: AppError) {}
}

protocol ClipboardMonitoring: AnyObject {
    var state: ClipboardMonitoringState { get }
    var delegate: ClipboardMonitoringDelegate? { get set }

    func start(interval: TimeInterval)
    func stop()
    func pause()
    func resume()
    func ignoreChange(changeCount: Int)
}

extension ClipboardMonitoring {
    func ignoreChange(changeCount: Int) {}
}
