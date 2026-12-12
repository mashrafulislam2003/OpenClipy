import AppKit
import XCTest
@testable import OpenClipy

private final class ExclusionSettings: CaptureExclusionsProviding {
    var exclusions = CaptureExclusions(bundleIdentifiers: [], contentTypes: [])

    func currentExclusions() -> CaptureExclusions {
        exclusions
    }
}

private final class ExclusionReader: ClipboardReading {
    var changeCount = 0
    var item: ClipboardSnapshotItem?

    func currentChangeCount() -> Int { changeCount }
    func readItem() throws -> ClipboardSnapshotItem? { item }
}

final class CaptureExclusionTests: XCTestCase {
    private var directory: URL!
    private var stack: StorageStack!
    private var history: ClipboardHistoryService!
    private var settings: ExclusionSettings!
    private var monitor: PasteboardMonitor!
    private var pipeline: HistoryCapturePipeline!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyExclusions-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        stack = try StorageBootstrapper.open(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        history = ClipboardHistoryService(
            store: stack.repository,
            attachments: stack.attachments,
            maintenance: stack.maintenance
        )
        settings = ExclusionSettings()
        monitor = PasteboardMonitor(reader: ExclusionReader(), logger: RecordingLogger())
        pipeline = HistoryCapturePipeline(
            monitor: monitor,
            history: history,
            logger: RecordingLogger(),
            exclusions: settings
        )
    }

    override func tearDownWithError() throws {
        pipeline.stop()
        stack.database.close()
        pipeline = nil
        monitor = nil
        settings = nil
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
        bundle: String? = "com.example",
        type: ClipboardContentType = .text,
        typeIdentifier: String = ClipboardTypeDetector.textType
    ) -> ClipboardSnapshotItem {
        ClipboardSnapshotItem(
            representations: [
                ClipboardSnapshotRepresentation(
                    pasteboardType: typeIdentifier,
                    data: Data(text.utf8)
                )
            ],
            source: ClipboardSource(bundleIdentifier: bundle, applicationName: "Example")
        )
    }

    private func deliver(_ item: ClipboardSnapshotItem) {
        pipeline.clipboardMonitor(monitor, didCapture: item)
        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
    }

    func testIncludedSnapshotIsRecorded() throws {
        deliver(snapshot())
        XCTAssertEqual(try history.count(), 1)
    }

    func testExcludedBundleIdentifierIsSkipped() throws {
        settings.exclusions = CaptureExclusions(
            bundleIdentifiers: ["com.example"],
            contentTypes: []
        )

        deliver(snapshot())

        XCTAssertEqual(try history.count(), 0)
    }

    func testExcludedContentTypeIsSkipped() throws {
        settings.exclusions = CaptureExclusions(
            bundleIdentifiers: [],
            contentTypes: [.image]
        )

        deliver(snapshot(
            text: "png-bytes",
            type: .image,
            typeIdentifier: ClipboardTypeDetector.pngType
        ))

        XCTAssertEqual(try history.count(), 0)
    }

    func testOtherTypesAreStillCaptured() throws {
        settings.exclusions = CaptureExclusions(
            bundleIdentifiers: [],
            contentTypes: [.image]
        )

        deliver(snapshot())

        XCTAssertEqual(try history.count(), 1)
    }
}
