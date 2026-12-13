import XCTest
@testable import OpenClipy

private final class TestClock {
    var now: Date = Date(timeIntervalSince1970: 1_000)
}

final class ClipboardHistoryServiceTests: XCTestCase {
    private var directory: URL!
    private var stack: StorageStack!
    private var clock: TestClock!
    private var service: ClipboardHistoryService!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyHistory-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        clock = TestClock()
        stack = try StorageBootstrapper.open(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        service = makeService()
    }

    override func tearDownWithError() throws {
        stack.database.close()
        service = nil
        stack = nil
        clock = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func makeService(policy: RetentionPolicy = .default) -> ClipboardHistoryService {
        ClipboardHistoryService(
            store: stack.repository,
            attachments: stack.attachments,
            maintenance: stack.maintenance,
            retention: RetentionManager(policy: policy),
            now: { self.clock.now }
        )
    }

    private func textSnapshot(_ value: String) -> ClipboardSnapshotItem {
        ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                data: Data(value.utf8)
            )
        ])
    }

    private func imageSnapshot() throws -> ClipboardSnapshotItem {
        let data = try XCTUnwrap(TestImageFactory.png(width: 24, height: 12))
        return ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.pngType,
                data: data
            )
        ])
    }

    func testAutomaticCategoriesAreAssignedOnCapture() throws {
        let text = try service.record(snapshot: textSnapshot("plain text"))
        XCTAssertEqual(text.categoryKey, "text")

        let email = try service.record(
            snapshot: textSnapshot("Contact alice@example.com for details")
        )
        XCTAssertEqual(email.categoryKey, "email")

        let code = try service.record(
            snapshot: textSnapshot("func hello() {\n    print(\"hi\")\n}")
        )
        XCTAssertEqual(code.categoryKey, "code")

        let image = try service.record(snapshot: imageSnapshot())
        XCTAssertEqual(image.categoryKey, "image")
    }

    func testEditTextUpdatesPreviewRepresentationAndFingerprint() throws {
        let entry = try service.record(snapshot: textSnapshot("hello"))
        let originalFingerprint = entry.contentFingerprint

        try service.editText("hello world", for: entry.id)

        let edited = try XCTUnwrap(try stack.repository.fetch(id: entry.id))
        XCTAssertEqual(edited.previewText, "hello world")
        XCTAssertEqual(edited.representations.first?.textValue, "hello world")
        XCTAssertNotEqual(edited.contentFingerprint, originalFingerprint)
        XCTAssertEqual(try service.count(), 1)
    }

    func testEditTextRejectsNonTextEntries() throws {
        let entry = try service.record(snapshot: imageSnapshot())

        XCTAssertThrowsError(try service.editText("text", for: entry.id)) { error in
            guard case .featureUnavailable(let feature) = error as? AppError else {
                return XCTFail("Expected feature unavailable")
            }
            XCTAssertEqual(feature, "text_editing")
        }
    }

    func testApplyRetentionPolicyCleansImmediately() throws {
        for value in ["one", "two", "three"] {
            clock.now = clock.now.addingTimeInterval(1)
            _ = try service.record(snapshot: textSnapshot(value))
        }
        XCTAssertEqual(try service.count(), 3)

        try service.applyRetentionPolicy(
            RetentionPolicy(maximumItemCount: 1, maximumAge: 100_000)
        )

        XCTAssertEqual(try service.count(), 1)
        XCTAssertEqual(try service.recentItems(limit: 5).first?.previewText, "three")
    }

    func testManualCategoryCorrection() throws {
        let entry = try service.record(snapshot: textSnapshot("hello"))

        try service.setCategory("email", for: [entry.id])
        XCTAssertEqual(try stack.repository.fetch(id: entry.id)?.categoryKey, "email")

        try service.setCategory(nil, for: [entry.id])
        XCTAssertNil(try stack.repository.fetch(id: entry.id)?.categoryKey)
    }

    func testInvalidManualCategoryIsRejected() throws {
        let entry = try service.record(snapshot: textSnapshot("hello"))

        XCTAssertThrowsError(try service.setCategory("bogus", for: [entry.id])) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "invalid_category")
        }
    }

    func testRecordsTextEntryWithInlineRepresentation() throws {
        let entry = try service.record(snapshot: textSnapshot("hello"))

        XCTAssertEqual(try service.count(), 1)
        XCTAssertEqual(entry.primaryType, .text)
        XCTAssertEqual(entry.previewText, "hello")
        XCTAssertEqual(entry.representations.count, 1)
        XCTAssertEqual(entry.representations.first?.storageKind, .inline)
        XCTAssertEqual(entry.representations.first?.textValue, "hello")
        XCTAssertTrue(try stack.maintenance.attachmentRelativePaths().isEmpty)
    }

    func testRecordsImageEntryWithAttachment() throws {
        let entry = try service.record(snapshot: imageSnapshot())

        XCTAssertEqual(entry.primaryType, .image)
        let representation = try XCTUnwrap(entry.representations.first)
        XCTAssertEqual(representation.storageKind, .attachment)
        let path = try XCTUnwrap(representation.attachmentRelativePath)
        XCTAssertFalse(try stack.attachments.load(relativePath: path).isEmpty)
    }

    func testRepeatedContentUpdatesExistingEntry() throws {
        let first = try service.record(snapshot: textSnapshot("same"))
        clock.now = Date(timeIntervalSince1970: 2_000)
        let second = try service.record(snapshot: textSnapshot("same"))

        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(try service.count(), 1)
        XCTAssertEqual(second.capturedAt, Date(timeIntervalSince1970: 2_000))
    }

    func testNonConsecutiveRepeatMovesEntryToTop() throws {
        let first = try service.record(snapshot: textSnapshot("alpha"))
        clock.now = Date(timeIntervalSince1970: 2_000)
        _ = try service.record(snapshot: textSnapshot("beta"))
        clock.now = Date(timeIntervalSince1970: 3_000)
        let repeated = try service.record(snapshot: textSnapshot("alpha"))

        XCTAssertEqual(repeated.id, first.id)
        XCTAssertEqual(try service.count(), 2)
        XCTAssertEqual(try service.recentItems(limit: 10).first?.previewText, "alpha")
    }

    func testRetrievalOrderAndLimit() throws {
        for (index, value) in ["one", "two", "three"].enumerated() {
            clock.now = Date(timeIntervalSince1970: TimeInterval(1_000 + index))
            _ = try service.record(snapshot: textSnapshot(value))
        }

        XCTAssertEqual(
            try service.recentItems(limit: 10).map { $0.previewText },
            ["three", "two", "one"]
        )
        XCTAssertEqual(try service.recentItems(limit: 1).count, 1)
    }

    func testPinningAndUnpinning() throws {
        let entry = try service.record(snapshot: textSnapshot("pin me"))

        try service.setPinned(true, for: entry.id)
        XCTAssertEqual(try stack.repository.fetch(id: entry.id)?.isPinned, true)

        try service.setPinned(false, for: entry.id)
        XCTAssertEqual(try stack.repository.fetch(id: entry.id)?.isPinned, false)
    }

    func testPinningMissingEntryThrows() {
        XCTAssertThrowsError(try service.setPinned(true, for: UUID())) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "entry_not_found")
        }
    }

    func testRemoveDeletesEntryAndAttachment() throws {
        let entry = try service.record(snapshot: imageSnapshot())
        XCTAssertFalse(try stack.maintenance.attachmentRelativePaths().isEmpty)

        try service.remove(id: entry.id)

        XCTAssertEqual(try service.count(), 0)
        XCTAssertTrue(try stack.maintenance.attachmentRelativePaths().isEmpty)
    }

    func testClearAllRemovesEntriesAndAttachments() throws {
        _ = try service.record(snapshot: textSnapshot("one"))
        _ = try service.record(snapshot: imageSnapshot())

        try service.clearAll()

        XCTAssertEqual(try service.count(), 0)
        XCTAssertTrue(try stack.maintenance.attachmentRelativePaths().isEmpty)
    }

    func testCountLimitIsEnforcedOnCapture() throws {
        service = makeService(policy: RetentionPolicy(maximumItemCount: 2, maximumAge: 100_000))

        for (index, value) in ["one", "two", "three"].enumerated() {
            clock.now = Date(timeIntervalSince1970: TimeInterval(1_000 + index))
            _ = try service.record(snapshot: textSnapshot(value))
        }

        XCTAssertEqual(try service.count(), 2)
        XCTAssertEqual(
            try service.recentItems(limit: 10).map { $0.previewText },
            ["three", "two"]
        )
    }

    func testPinnedEntriesSurviveCountCleanup() throws {
        service = makeService(policy: RetentionPolicy(maximumItemCount: 1, maximumAge: 100_000))

        clock.now = Date(timeIntervalSince1970: 1_000)
        let pinned = try service.record(snapshot: textSnapshot("pinned"))
        try service.setPinned(true, for: pinned.id)

        clock.now = Date(timeIntervalSince1970: 2_000)
        _ = try service.record(snapshot: textSnapshot("second"))
        clock.now = Date(timeIntervalSince1970: 3_000)
        _ = try service.record(snapshot: textSnapshot("third"))

        let remaining = try service.recentItems(limit: 10)
        XCTAssertEqual(remaining.count, 2)
        XCTAssertTrue(remaining.contains { $0.id == pinned.id })
        XCTAssertTrue(remaining.contains { $0.previewText == "third" })
    }

    func testAgeLimitIsEnforcedOnCapture() throws {
        service = makeService(policy: RetentionPolicy(maximumItemCount: 100, maximumAge: 60))

        clock.now = Date(timeIntervalSince1970: 1_000)
        _ = try service.record(snapshot: textSnapshot("old"))

        clock.now = Date(timeIntervalSince1970: 1_100)
        _ = try service.record(snapshot: textSnapshot("new"))

        XCTAssertEqual(try service.count(), 1)
        XCTAssertEqual(try service.recentItems(limit: 10).first?.previewText, "new")
    }

    func testPinnedEntriesSurviveAgeCleanup() throws {
        service = makeService(policy: RetentionPolicy(maximumItemCount: 100, maximumAge: 60))

        clock.now = Date(timeIntervalSince1970: 1_000)
        let pinned = try service.record(snapshot: textSnapshot("pinned-old"))
        try service.setPinned(true, for: pinned.id)

        clock.now = Date(timeIntervalSince1970: 2_000)
        _ = try service.record(snapshot: textSnapshot("new"))

        XCTAssertEqual(try service.count(), 2)
        XCTAssertTrue(try service.recentItems(limit: 10).contains { $0.id == pinned.id })
    }

    func testExplicitCleanupReturnsRemovedIdentifiers() throws {
        service = makeService(policy: RetentionPolicy(maximumItemCount: 10, maximumAge: 50))
        clock.now = Date(timeIntervalSince1970: 1_000)
        let old = try service.record(snapshot: textSnapshot("old"))
        clock.now = Date(timeIntervalSince1970: 1_040)
        _ = try service.record(snapshot: textSnapshot("new"))

        clock.now = Date(timeIntervalSince1970: 1_060)
        let removed = try service.cleanup()

        XCTAssertEqual(removed, [old.id])
        XCTAssertFalse(try service.recentItems(limit: 10).contains { $0.id == old.id })
    }

    func testNotesAndShortcutPersistOnItem() throws {
        let item = try service.record(snapshot: textSnapshot("noted"))
        let shortcut = HotKey(keyCode: 9, modifiers: HotKey.command | HotKey.option)

        try service.setNotes("Launch context", for: item.id)
        try service.setShortcut(shortcut, for: item.id)

        let fetched = try XCTUnwrap(service.item(id: item.id))
        XCTAssertEqual(fetched.notes, "Launch context")
        XCTAssertEqual(fetched.shortcut, shortcut)
    }

    func testScreenshotFolderImportsNewImages() throws {
        let screenshotDirectory = directory.appendingPathComponent("Screenshots", isDirectory: true)
        try FileManager.default.createDirectory(
            at: screenshotDirectory,
            withIntermediateDirectories: true
        )
        let png = try XCTUnwrap(TestImageFactory.png(width: 24, height: 12))
        try png.write(to: screenshotDirectory.appendingPathComponent("Screenshot 2026-01-01.png"))

        let monitor = ScreenshotFolderMonitor(
            history: service,
            logger: RecordingLogger(),
            fileManager: .default
        )
        let snapshots = monitor.importNewFiles(
            in: screenshotDirectory,
            modifiedAfter: Date(timeIntervalSince1970: 0)
        )
        XCTAssertEqual(snapshots.count, 1)

        let item = try service.record(snapshot: snapshots[0])
        XCTAssertTrue(item.isScreenshot)
        XCTAssertEqual(item.primaryType, .image)
        XCTAssertEqual(item.imageWidth, 24)
        XCTAssertEqual(item.imageHeight, 12)
        XCTAssertEqual(item.source.bundleIdentifier, "com.apple.screencapture")

        XCTAssertTrue(
            monitor.importNewFiles(
                in: screenshotDirectory,
                modifiedAfter: Date(timeIntervalSince1970: 0)
            ).isEmpty
        )
    }

    func testEmptySnapshotIsRejected() {
        XCTAssertThrowsError(try service.record(snapshot: ClipboardSnapshotItem(representations: [])))
    }

    func testCompletionAPIReportsRecord() throws {
        let queue = DispatchQueue(label: "org.openclipy.tests.history.callback")
        let service = ClipboardHistoryService(
            store: stack.repository,
            attachments: stack.attachments,
            maintenance: stack.maintenance,
            now: { self.clock.now },
            callbackQueue: queue
        )
        let expectation = expectation(description: "record delivered")
        var delivered: Result<ClipboardItem, AppError>?

        service.record(snapshot: textSnapshot("async")) { result in
            delivered = result
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 2)
        XCTAssertEqual(try? delivered?.get().previewText, "async")
    }
}
