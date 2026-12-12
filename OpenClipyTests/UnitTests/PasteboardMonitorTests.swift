import XCTest
@testable import OpenClipy

private enum FakeReaderError: Error {
    case unavailable
}

private final class FakeClipboardReader: ClipboardReading {
    var changeCount = 0
    var item: ClipboardSnapshotItem?
    var error: Error?
    private(set) var readCount = 0

    func currentChangeCount() -> Int {
        changeCount
    }

    func readItem() throws -> ClipboardSnapshotItem? {
        readCount += 1
        if let error = error {
            throw error
        }
        return item
    }
}

private final class MonitorRecorder: ClipboardMonitoringDelegate {
    private(set) var captured: [ClipboardSnapshotItem] = []
    private(set) var failures: [AppError] = []
    var onCapture: (() -> Void)?
    var onFailure: (() -> Void)?

    func clipboardMonitor(_ monitor: ClipboardMonitoring, didCapture item: ClipboardSnapshotItem) {
        captured.append(item)
        onCapture?()
    }

    func clipboardMonitor(_ monitor: ClipboardMonitoring, didFailWith error: AppError) {
        failures.append(error)
        onFailure?()
    }
}

final class PasteboardMonitorTests: XCTestCase {
    private var reader: FakeClipboardReader!
    private var logger: RecordingLogger!
    private var monitor: PasteboardMonitor!
    private var recorder: MonitorRecorder!

    private var snapshot: ClipboardSnapshotItem {
        ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                data: Data("hello".utf8)
            )
        ])
    }

    override func setUp() {
        super.setUp()
        reader = FakeClipboardReader()
        logger = RecordingLogger()
        recorder = MonitorRecorder()
        monitor = PasteboardMonitor(reader: reader, logger: logger)
        monitor.delegate = recorder
    }

    override func tearDown() {
        monitor.stop()
        monitor = nil
        recorder = nil
        logger = nil
        reader = nil
        super.tearDown()
    }

    func testStartBaselinesWithoutCapturingExistingContent() {
        reader.changeCount = 7
        reader.item = snapshot

        monitor.start(interval: 3600)

        XCTAssertEqual(monitor.state, .running)
        XCTAssertFalse(monitor.poll())
        XCTAssertEqual(reader.readCount, 0)
    }

    func testDetectsChangeAndDeliversCapture() {
        monitor.start(interval: 3600)
        reader.changeCount = 1
        reader.item = snapshot

        let expectation = expectation(description: "capture delivered")
        recorder.onCapture = { expectation.fulfill() }

        XCTAssertTrue(monitor.poll())
        wait(for: [expectation], timeout: 2)

        XCTAssertEqual(recorder.captured.count, 1)
        XCTAssertEqual(recorder.captured.first?.representations.count, 1)
        XCTAssertTrue(recorder.failures.isEmpty)
    }

    func testSameChangeCountIsNotReadTwice() {
        monitor.start(interval: 3600)
        reader.changeCount = 1
        reader.item = snapshot

        let expectation = expectation(description: "capture delivered")
        recorder.onCapture = { expectation.fulfill() }

        XCTAssertTrue(monitor.poll())
        wait(for: [expectation], timeout: 2)

        XCTAssertFalse(monitor.poll())
        XCTAssertEqual(reader.readCount, 1)
    }

    func testConsecutiveDuplicateContentIsSuppressed() {
        monitor.start(interval: 3600)

        let firstCapture = expectation(description: "first capture")
        recorder.onCapture = { firstCapture.fulfill() }

        reader.changeCount = 1
        reader.item = snapshot
        XCTAssertTrue(monitor.poll())
        wait(for: [firstCapture], timeout: 2)

        let noSecondCapture = expectation(description: "duplicate suppressed")
        noSecondCapture.isInverted = true
        recorder.onCapture = { noSecondCapture.fulfill() }

        reader.changeCount = 2
        XCTAssertTrue(monitor.poll())
        wait(for: [noSecondCapture], timeout: 0.5)

        XCTAssertEqual(recorder.captured.count, 1)
    }

    func testPauseStopsCaptureAndResumeRebaselines() {
        monitor.start(interval: 3600)

        let firstCapture = expectation(description: "first capture")
        recorder.onCapture = { firstCapture.fulfill() }
        reader.changeCount = 1
        reader.item = snapshot
        monitor.poll()
        wait(for: [firstCapture], timeout: 2)

        monitor.pause()
        XCTAssertEqual(monitor.state, .paused)

        reader.changeCount = 2
        XCTAssertFalse(monitor.poll())
        XCTAssertEqual(recorder.captured.count, 1)

        monitor.resume()
        XCTAssertEqual(monitor.state, .running)
        XCTAssertFalse(monitor.poll())
    }

    func testStopAllowsRestart() {
        monitor.start(interval: 3600)
        monitor.stop()

        XCTAssertEqual(monitor.state, .stopped)
        XCTAssertFalse(monitor.poll())

        monitor.start(interval: 3600)
        XCTAssertEqual(monitor.state, .running)
    }

    func testReadFailureIsReportedAndMonitoringContinues() {
        monitor.start(interval: 3600)
        reader.error = FakeReaderError.unavailable
        reader.changeCount = 1

        let failureExpectation = expectation(description: "failure reported")
        recorder.onFailure = { failureExpectation.fulfill() }

        XCTAssertTrue(monitor.poll())
        wait(for: [failureExpectation], timeout: 2)

        XCTAssertEqual(recorder.failures, [.clipboardFailure(operation: "read_snapshot")])

        let captureExpectation = expectation(description: "capture after recovery")
        recorder.onCapture = { captureExpectation.fulfill() }
        reader.error = nil
        reader.item = snapshot
        reader.changeCount = 2

        XCTAssertTrue(monitor.poll())
        wait(for: [captureExpectation], timeout: 2)

        XCTAssertEqual(recorder.captured.count, 1)
        XCTAssertEqual(monitor.state, .running)
    }

    func testEmptySnapshotIsIgnored() {
        monitor.start(interval: 3600)
        reader.changeCount = 1
        reader.item = ClipboardSnapshotItem(representations: [])

        XCTAssertTrue(monitor.poll())

        let noCapture = expectation(description: "no capture for empty snapshot")
        noCapture.isInverted = true
        recorder.onCapture = { noCapture.fulfill() }
        wait(for: [noCapture], timeout: 0.5)

        XCTAssertTrue(recorder.captured.isEmpty)
    }
}
