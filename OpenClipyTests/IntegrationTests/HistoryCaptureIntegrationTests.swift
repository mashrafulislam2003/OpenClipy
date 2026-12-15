import XCTest
@testable import OpenClipy

private final class PipelineFakeReader: ClipboardReading {
    var changeCount = 0
    var item: ClipboardSnapshotItem?

    func currentChangeCount() -> Int {
        changeCount
    }

    func readItem() throws -> ClipboardSnapshotItem? {
        item
    }
}

private final class PipelineTestLogger: Logging {
    private(set) var events: [LogEvent] = []

    func log(_ event: LogEvent) {
        events.append(event)
    }
}

final class HistoryCaptureIntegrationTests: XCTestCase {
    private var directory: URL!
    private var stack: StorageStack!
    private var reader: PipelineFakeReader!
    private var monitor: PasteboardMonitor!
    private var service: ClipboardHistoryService!
    private var pipeline: HistoryCapturePipeline!
    private var eventBus: EventBus!
    private var subscriptions: [EventSubscription] = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyCapture-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        stack = try StorageBootstrapper.open(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        eventBus = EventBus()
        reader = PipelineFakeReader()
        let logger = PipelineTestLogger()
        monitor = PasteboardMonitor(reader: reader, logger: logger)
        service = ClipboardHistoryService(
            store: stack.repository,
            attachments: stack.attachments,
            maintenance: stack.maintenance,
            events: eventBus
        )
        pipeline = HistoryCapturePipeline(monitor: monitor, history: service, logger: logger)
    }

    override func tearDownWithError() throws {
        for subscription in subscriptions {
            subscription.cancel()
        }
        subscriptions.removeAll()
        pipeline?.stop()
        stack?.database.close()
        pipeline = nil
        service = nil
        monitor = nil
        reader = nil
        eventBus = nil
        stack = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func waitForHistoryChange() -> XCTestExpectation {
        let expectation = expectation(description: "history changed")
        let subscription = eventBus.subscribe { event in
            if event == .historyChanged {
                expectation.fulfill()
            }
        }
        subscriptions.append(subscription)
        return expectation
    }

    func testCapturedTextIsStoredAutomatically() throws {
        pipeline.start(interval: 3_600)
        let expectation = waitForHistoryChange()

        reader.changeCount = 1
        reader.item = ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                data: Data("captured".utf8)
            )
        ])
        XCTAssertTrue(monitor.poll())

        wait(for: [expectation], timeout: 3)
        XCTAssertEqual(try stack.repository.count(), 1)
        XCTAssertEqual(try stack.repository.fetchRecent(limit: 1).first?.previewText, "captured")
    }

    func testCapturedImageStoresAttachmentAutomatically() throws {
        pipeline.start(interval: 3_600)
        let expectation = waitForHistoryChange()

        let imageData = try XCTUnwrap(TestImageFactory.png(width: 20, height: 10))
        reader.changeCount = 1
        reader.item = ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.pngType,
                data: imageData
            )
        ])
        XCTAssertTrue(monitor.poll())

        wait(for: [expectation], timeout: 3)
        let entry = try XCTUnwrap(try stack.repository.fetchRecent(limit: 1).first)
        XCTAssertEqual(entry.primaryType, .image)
        XCTAssertEqual(try stack.maintenance.attachmentRelativePaths().count, 1)
    }

    func testPipelineStopsMonitoring() {
        pipeline.start(interval: 3_600)
        XCTAssertTrue(pipeline.isRunning)
        pipeline.stop()
        XCTAssertFalse(pipeline.isRunning)
        XCTAssertEqual(monitor.state, .stopped)
    }
}
