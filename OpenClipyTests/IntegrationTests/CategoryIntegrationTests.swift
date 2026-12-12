import XCTest
@testable import OpenClipy

final class CategoryIntegrationTests: XCTestCase {
    private var directory: URL!
    private var stack: StorageStack!
    private var history: ClipboardHistoryService!
    private var search: ClipboardSearchService!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyCategories-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        stack = try StorageBootstrapper.open(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        history = ClipboardHistoryService(
            store: stack.repository,
            attachments: stack.attachments,
            maintenance: stack.maintenance
        )
        search = ClipboardSearchService(store: stack.repository)
    }

    override func tearDownWithError() throws {
        stack.database.close()
        stack = nil
        history = nil
        search = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func snapshot(_ text: String) -> ClipboardSnapshotItem {
        ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                data: Data(text.utf8)
            )
        ])
    }

    func testCaptureAssignsCategoriesAndSearchFiltersByCategory() throws {
        let email = try history.record(snapshot: snapshot("Contact alice@example.com"))
        let code = try history.record(
            snapshot: snapshot("func hello() {\n    print(\"hi\")\n}")
        )
        let phone = try history.record(snapshot: snapshot("Call +1 (415) 555-0132"))
        let imageData = try XCTUnwrap(TestImageFactory.png(width: 12, height: 12))
        let image = try history.record(snapshot: ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.pngType,
                data: imageData
            )
        ]))

        XCTAssertEqual(email.categoryKey, "email")
        XCTAssertEqual(code.categoryKey, "code")
        XCTAssertEqual(phone.categoryKey, "phone")
        XCTAssertEqual(image.categoryKey, "image")

        var emailFilter = SearchFilters()
        emailFilter.categoryKeys = ["email"]
        let emailResults = try search.search(
            SearchQuery(text: "", filters: emailFilter),
            limit: 10
        )
        XCTAssertEqual(emailResults.map { $0.id }, [email.id])

        var codeFilter = SearchFilters()
        codeFilter.categoryKeys = ["code"]
        XCTAssertEqual(
            try search.search(SearchQuery(text: "", filters: codeFilter), limit: 10).map { $0.id },
            [code.id]
        )
    }

    func testManualCorrectionMovesItemBetweenCategories() throws {
        let email = try history.record(snapshot: snapshot("alice@example.com"))

        try history.setCategory("code", for: [email.id])

        var emailFilter = SearchFilters()
        emailFilter.categoryKeys = ["email"]
        XCTAssertTrue(try search.search(SearchQuery(text: "", filters: emailFilter), limit: 10).isEmpty)

        var codeFilter = SearchFilters()
        codeFilter.categoryKeys = ["code"]
        XCTAssertEqual(
            try search.search(SearchQuery(text: "", filters: codeFilter), limit: 10).map { $0.id },
            [email.id]
        )

        try history.setCategory(nil, for: [email.id])
        XCTAssertNil(try stack.repository.fetch(id: email.id)?.categoryKey)
    }

    func testUnclassifiedContentRemainsUncategorized() throws {
        let entry = try history.record(snapshot: ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: "com.example.private",
                data: Data([0x01])
            )
        ]))

        XCTAssertNil(entry.categoryKey)
    }

    func testRecopyPreservesManualCorrection() throws {
        _ = try history.record(snapshot: snapshot("alice@example.com"))
        let corrected = try XCTUnwrap(try stack.repository.fetchAll().first)
        try history.setCategory("code", for: [corrected.id])

        _ = try history.record(snapshot: snapshot("alice@example.com"))

        XCTAssertEqual(try stack.repository.fetch(id: corrected.id)?.categoryKey, "code")
    }
}
