import XCTest
@testable import OpenClipy

final class SQLiteHistoryRepositoryTests: XCTestCase {
    private var directory: URL!
    private var database: SQLiteDatabase!
    private var repository: SQLiteHistoryRepository!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyRepository-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        database = try SQLiteDatabase(path: directory.appendingPathComponent("test.sqlite").path)
        try MigrationRunner().migrate(database)
        repository = SQLiteHistoryRepository(database: database)
    }

    override func tearDownWithError() throws {
        database.close()
        repository = nil
        database = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func makeItem(
        id: UUID = UUID(),
        preview: String = "preview",
        capturedAt: TimeInterval = 0,
        isPinned: Bool = false
    ) -> ClipboardItem {
        ClipboardItem(
            id: id,
            primaryType: .text,
            previewText: preview,
            source: ClipboardSource(bundleIdentifier: "com.example.app", applicationName: "Example"),
            capturedAt: Date(timeIntervalSince1970: capturedAt),
            contentFingerprint: "fingerprint-\(id.uuidString)",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: "public.utf8-plain-text",
                    storageKind: .inline,
                    textValue: "hello",
                    byteCount: 5
                ),
                ClipboardRepresentation(
                    pasteboardType: "public.html",
                    storageKind: .inline,
                    byteCount: 12
                )
            ],
            isPinned: isPinned,
            categoryKey: "text"
        )
    }

    func testInsertAndFetchRoundTrip() throws {
        let item = makeItem()
        try repository.insert(item)

        let fetched = try XCTUnwrap(repository.fetch(id: item.id))

        XCTAssertEqual(fetched.id, item.id)
        XCTAssertEqual(fetched.primaryType, .text)
        XCTAssertEqual(fetched.previewText, "preview")
        XCTAssertEqual(fetched.source, item.source)
        XCTAssertEqual(fetched.capturedAt, item.capturedAt)
        XCTAssertEqual(fetched.contentFingerprint, item.contentFingerprint)
        XCTAssertEqual(fetched.categoryKey, "text")
        XCTAssertEqual(fetched.representations.map { $0.pasteboardType }, ["public.utf8-plain-text", "public.html"])
        XCTAssertEqual(fetched.representations.first?.textValue, "hello")
        XCTAssertEqual(fetched.representations.last?.byteCount, 12)
    }

    func testNotesMetadataAndShortcutRoundTrip() throws {
        let shortcut = HotKey(keyCode: 9, modifiers: HotKey.command | HotKey.option)
        let item = ClipboardItem(
            primaryType: .file,
            previewText: "Launch Brief.pdf",
            capturedAt: Date(timeIntervalSince1970: 10),
            contentFingerprint: "fp-metadata",
            representations: [],
            notes: "Hero banner for launch landing page.",
            imageWidth: 1920,
            imageHeight: 1080,
            fileMetadata: ClipboardFileMetadata(
                isDirectory: false,
                fileExtension: "pdf",
                byteCount: 2_400_000
            ),
            isScreenshot: true,
            shortcut: shortcut
        )
        try repository.insert(item)

        let fetched = try XCTUnwrap(repository.fetch(id: item.id))
        XCTAssertEqual(fetched.notes, item.notes)
        XCTAssertEqual(fetched.imageWidth, 1920)
        XCTAssertEqual(fetched.imageHeight, 1080)
        XCTAssertEqual(fetched.fileMetadata, item.fileMetadata)
        XCTAssertTrue(fetched.isScreenshot)
        XCTAssertEqual(fetched.shortcut, shortcut)

        try repository.updateNotes("Updated note", for: item.id)
        try repository.updateShortcut(nil, for: item.id)
        let updated = try XCTUnwrap(repository.fetch(id: item.id))
        XCTAssertEqual(updated.notes, "Updated note")
        XCTAssertNil(updated.shortcut)
    }

    func testFetchMissingReturnsNil() throws {
        XCTAssertNil(try repository.fetch(id: UUID()))
    }

    func testCountAndDelete() throws {
        let first = makeItem()
        let second = makeItem()

        try repository.insert(first)
        try repository.insert(second)
        XCTAssertEqual(try repository.count(), 2)

        try repository.delete(id: first.id)
        XCTAssertEqual(try repository.count(), 1)
        XCTAssertNil(try repository.fetch(id: first.id))

        try repository.delete(id: first.id)
        XCTAssertEqual(try repository.count(), 1)
    }

    func testDeleteAll() throws {
        try repository.insert(makeItem())
        try repository.insert(makeItem())

        try repository.deleteAll()

        XCTAssertEqual(try repository.count(), 0)
        let representations = try database.query("SELECT COUNT(*) AS count FROM representations") {
            $0.int("count")
        }.first
        XCTAssertEqual(representations, 0)
    }

    func testFetchRecentOrdersByCaptureDateAndRespectsLimit() throws {
        let oldest = makeItem(preview: "oldest", capturedAt: 100)
        let newest = makeItem(preview: "newest", capturedAt: 300)
        let middle = makeItem(preview: "middle", capturedAt: 200)

        try repository.insert(oldest)
        try repository.insert(newest)
        try repository.insert(middle)

        let all = try repository.fetchRecent(limit: 10).map { $0.previewText }
        XCTAssertEqual(all, ["newest", "middle", "oldest"])

        let limited = try repository.fetchRecent(limit: 2).map { $0.previewText }
        XCTAssertEqual(limited, ["newest", "middle"])

        XCTAssertTrue(try repository.fetchRecent(limit: 0).isEmpty)
    }

    func testUpdateReplacesFieldsAndRepresentations() throws {
        let item = makeItem()
        try repository.insert(item)

        let updated = ClipboardItem(
            id: item.id,
            primaryType: .richText,
            previewText: "updated",
            source: item.source,
            capturedAt: item.capturedAt,
            contentFingerprint: item.contentFingerprint,
            representations: [
                ClipboardRepresentation(
                    pasteboardType: "public.rtf",
                    storageKind: .inline,
                    byteCount: 9
                )
            ],
            isPinned: true,
            categoryKey: "richText",
            lastUsedAt: Date(timeIntervalSince1970: 42)
        )

        try repository.update(updated)

        let fetched = try XCTUnwrap(repository.fetch(id: item.id))
        XCTAssertEqual(fetched.previewText, "updated")
        XCTAssertTrue(fetched.isPinned)
        XCTAssertEqual(fetched.lastUsedAt, Date(timeIntervalSince1970: 42))
        XCTAssertEqual(fetched.representations.map { $0.pasteboardType }, ["public.rtf"])
    }

    func testUpdateMissingEntryThrows() {
        XCTAssertThrowsError(try repository.update(makeItem())) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "entry_not_found")
        }
    }

    func testDuplicateIdentifierIsRejected() throws {
        let item = makeItem()
        try repository.insert(item)

        XCTAssertThrowsError(try repository.insert(item))
        XCTAssertEqual(try repository.count(), 1)
    }

    func testCorruptRowIsReported() throws {
        try database.execute(
            "INSERT INTO entries (id, captured_at, content_fingerprint) VALUES ('not-a-uuid', 0, 'fp')"
        )

        XCTAssertThrowsError(try repository.fetchRecent(limit: 10)) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "decode_entry")
        }
    }

    func testCompletionAPIReportsResults() throws {
        let item = makeItem()
        try repository.insert(item)

        let queue = DispatchQueue(label: "org.openclipy.tests.callback")
        let repository = SQLiteHistoryRepository(database: database, callbackQueue: queue)
        let expectation = expectation(description: "count delivered")
        var delivered: Result<Int, AppError>?

        repository.count { result in
            delivered = result
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 2)
        XCTAssertEqual(try? delivered?.get(), 1)
    }
}
