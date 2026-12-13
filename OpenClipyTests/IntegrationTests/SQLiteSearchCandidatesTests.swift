import XCTest
@testable import OpenClipy

final class SQLiteSearchCandidatesTests: XCTestCase {
    private var directory: URL!
    private var database: SQLiteDatabase!
    private var repository: SQLiteHistoryRepository!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipySearch-\(UUID().uuidString)", isDirectory: true)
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
        _ preview: String,
        capturedAt: TimeInterval,
        categoryKey: String? = nil
    ) -> ClipboardItem {
        ClipboardItem(
            primaryType: .text,
            previewText: preview,
            source: ClipboardSource(bundleIdentifier: "com.example", applicationName: "Example"),
            capturedAt: Date(timeIntervalSince1970: capturedAt),
            contentFingerprint: "fp-\(preview)",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.textType,
                    storageKind: .inline,
                    textValue: preview,
                    byteCount: preview.utf8.count
                )
            ],
            categoryKey: categoryKey
        )
    }

    private func addTag(named name: String, normalized: String, to entryID: UUID) throws {
        try addTag(named: name, normalized: normalized, to: [entryID])
    }

    private func addTag(named name: String, normalized: String, to entryIDs: [UUID]) throws {
        let tagID = UUID()
        try database.execute(
            "INSERT INTO tags (id, name, normalized_name) VALUES (?, ?, ?)",
            [.text(tagID.uuidString), .text(name), .text(normalized)]
        )
        for entryID in entryIDs {
            try database.execute(
                "INSERT INTO entry_tags (entry_id, tag_id) VALUES (?, ?)",
                [.text(entryID.uuidString), .text(tagID.uuidString)]
            )
        }
    }

    private func addCollection(named name: String, to entryID: UUID) throws -> UUID {
        let collectionID = UUID()
        try database.execute(
            "INSERT INTO collections (id, name, created_at, sort_order) VALUES (?, ?, ?, ?)",
            [.text(collectionID.uuidString), .text(name), .double(0), .integer(0)]
        )
        try database.execute(
            "INSERT INTO entry_collections (entry_id, collection_id) VALUES (?, ?)",
            [.text(entryID.uuidString), .text(collectionID.uuidString)]
        )
        return collectionID
    }

    func testCandidatesAreLightweightAndHydrateOnDemand() throws {
        let first = makeItem("alpha", capturedAt: 1)
        let second = makeItem("beta", capturedAt: 2)
        try repository.insert(first)
        try repository.insert(second)

        let candidates = try repository.fetchCandidates(filters: SearchFilters())
        XCTAssertEqual(candidates.map { $0.previewText }, ["beta", "alpha"])
        XCTAssertTrue(candidates.allSatisfy { $0.representations.isEmpty })

        let hydrated = try repository.fetchItems(ids: [first.id, second.id])
        XCTAssertEqual(hydrated.map { $0.id }, [first.id, second.id])
        XCTAssertEqual(hydrated.first?.representations.count, 1)
    }

    func testTagFilterUsesNormalizedName() throws {
        let tagged = makeItem("tagged", capturedAt: 3)
        try repository.insert(tagged)
        try repository.insert(makeItem("untagged", capturedAt: 2))
        try addTag(named: "Work", normalized: "work", to: tagged.id)

        var filters = SearchFilters()
        filters.tagNames = ["Work"]

        let candidates = try repository.fetchCandidates(filters: filters)
        XCTAssertEqual(candidates.map { $0.previewText }, ["tagged"])
    }

    func testCollectionFilter() throws {
        let collected = makeItem("collected", capturedAt: 3)
        try repository.insert(collected)
        try repository.insert(makeItem("other", capturedAt: 2))
        let collectionID = try addCollection(named: "Project", to: collected.id)

        var filters = SearchFilters()
        filters.collectionIDs = [collectionID]

        let candidates = try repository.fetchCandidates(filters: filters)
        XCTAssertEqual(candidates.map { $0.previewText }, ["collected"])
    }

    func testCombinedTagAndCollectionFiltersRequireBoth() throws {
        let both = makeItem("both", capturedAt: 4)
        let tagOnly = makeItem("tag only", capturedAt: 3)
        try repository.insert(both)
        try repository.insert(tagOnly)
        try addTag(named: "Work", normalized: "work", to: [both.id, tagOnly.id])
        let collectionID = try addCollection(named: "Project", to: both.id)

        var filters = SearchFilters()
        filters.tagNames = ["work"]
        filters.collectionIDs = [collectionID]

        let candidates = try repository.fetchCandidates(filters: filters)
        XCTAssertEqual(candidates.map { $0.previewText }, ["both"])
    }

    func testUnknownTagReturnsNoCandidates() throws {
        try repository.insert(makeItem("alpha", capturedAt: 1))
        var filters = SearchFilters()
        filters.tagNames = ["missing"]

        XCTAssertTrue(try repository.fetchCandidates(filters: filters).isEmpty)
    }

    func testServiceCombinesSqlAndTextFilters() throws {
        let tagged = makeItem("find me", capturedAt: 5)
        try repository.insert(tagged)
        try repository.insert(makeItem("other", capturedAt: 4))
        try addTag(named: "Work", normalized: "work", to: tagged.id)

        var filters = SearchFilters()
        filters.tagNames = ["Work"]
        let service = ClipboardSearchService(store: repository)

        let results = try service.search(SearchQuery(text: "find", filters: filters), limit: 10)
        XCTAssertEqual(results.map { $0.previewText }, ["find me"])
    }
}
