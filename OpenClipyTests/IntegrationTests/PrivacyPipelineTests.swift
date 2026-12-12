import AppKit
import XCTest
@testable import OpenClipy

private final class FakePrivacyProvider: PrivacyFilteringProviding {
    var ignoredTypes: Set<String> = []
    var filtersAllText = false
    private(set) var filteredTexts: [String] = []

    func ignoresPasteboardTypes(_ pasteboardTypes: Set<String>) -> Bool {
        !pasteboardTypes.isDisjoint(with: ignoredTypes)
    }

    func shouldFilterText(_ text: String) -> Bool {
        filteredTexts.append(text)
        return filtersAllText
    }
}

private final class PrivacyReader: ClipboardReading {
    func currentChangeCount() -> Int { 0 }
    func readItem() throws -> ClipboardSnapshotItem? { nil }
}

final class PrivacyPipelineTests: XCTestCase {
    private var directory: URL!
    private var stack: StorageStack!
    private var history: ClipboardHistoryService!
    private var privacy: FakePrivacyProvider!
    private var logger: RecordingLogger!
    private var monitor: PasteboardMonitor!
    private var pipeline: HistoryCapturePipeline!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyPrivacy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        stack = try StorageBootstrapper.open(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        history = ClipboardHistoryService(
            store: stack.repository,
            attachments: stack.attachments,
            maintenance: stack.maintenance
        )
        privacy = FakePrivacyProvider()
        logger = RecordingLogger()
        monitor = PasteboardMonitor(reader: PrivacyReader(), logger: logger)
        pipeline = HistoryCapturePipeline(
            monitor: monitor,
            history: history,
            logger: logger,
            privacy: privacy
        )
    }

    override func tearDownWithError() throws {
        pipeline.stop()
        stack.database.close()
        pipeline = nil
        monitor = nil
        logger = nil
        privacy = nil
        history = nil
        stack = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func snapshot(
        text: String = "hello",
        types: [String] = [ClipboardTypeDetector.textType]
    ) -> ClipboardSnapshotItem {
        ClipboardSnapshotItem(
            representations: types.map {
                ClipboardSnapshotRepresentation(pasteboardType: $0, data: Data(text.utf8))
            },
            source: ClipboardSource(bundleIdentifier: "com.example", applicationName: "Example")
        )
    }

    private func deliver(_ item: ClipboardSnapshotItem) {
        pipeline.clipboardMonitor(monitor, didCapture: item)
        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
    }

    func testConcealedPasteboardTypeIsSkipped() throws {
        privacy.ignoredTypes = ["org.nspasteboard.ConcealedType"]

        deliver(snapshot(types: [ClipboardTypeDetector.textType, "org.nspasteboard.ConcealedType"]))

        XCTAssertEqual(try history.count(), 0)
        XCTAssertTrue(logger.events.contains { $0.name == "capture_skipped" })
    }

    func testSensitiveTextIsSkippedWhenFilteringEnabled() throws {
        privacy.filtersAllText = true

        deliver(snapshot(text: "password=hunter2hunter2"))

        XCTAssertEqual(try history.count(), 0)
        XCTAssertTrue(logger.events.contains { $0.name == "capture_skipped" })
    }

    func testTextIsCapturedWhenFilteringAllowsIt() throws {
        privacy.filtersAllText = false

        deliver(snapshot(text: "ordinary text"))

        XCTAssertEqual(try history.count(), 1)
    }

    func testLoggerNeverContainsClipboardPayload() throws {
        privacy.filtersAllText = true
        let secret = "password=superSecretValue123"

        deliver(snapshot(text: secret))

        for event in logger.events {
            for value in event.values.values {
                if case .identifier(let identifier) = value {
                    XCTAssertFalse(identifier.contains("superSecretValue"))
                }
            }
            XCTAssertFalse(event.formattedMessage().contains("superSecretValue"))
        }
    }

    func testPasteboardTypesAreAlwaysChecked() throws {
        privacy.filtersAllText = false
        privacy.ignoredTypes = ["org.nspasteboard.TransientType"]

        deliver(snapshot(types: ["org.nspasteboard.TransientType"]))

        XCTAssertEqual(try history.count(), 0)
    }
}
