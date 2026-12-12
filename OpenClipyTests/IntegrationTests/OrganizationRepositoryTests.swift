import XCTest
@testable import OpenClipy

final class OrganizationRepositoryTests: XCTestCase {
    private var directory: URL!
    private var database: SQLiteDatabase!
    private var repository: SQLiteHistoryRepository!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyOrgRepo-\(UUID().uuidString)", isDirectory: true)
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

    private func makeItem(_ preview: String) -> ClipboardItem {
        ClipboardItem(
            primaryType: .text,
            previewText: preview,
            capturedAt: Date(timeIntervalSince1970: 1_000),
            contentFingerprint: "fp-\(preview)",
            representations: []
        )
    }

    func testCollectionCRUDAndOrdering() throws {
        let alpha = try repository.insertCollection(name: "Alpha", createdAt: Date(timeIntervalSince1970: 1))
        _ = try repository.insertCollection(name: "Beta", createdAt: Date(timeIntervalSince1970: 2))

        XCTAssertEqual(try repository.fetchCollections().map { $0.name }, ["Alpha", "Beta"])

        try repository.renameCollection(id: alpha.id, name: "Archive")
        XCTAssertEqual(try repository.fetchCollections().first?.name, "Archive")

        try repository.deleteCollection(id: alpha.id)
        XCTAssertEqual(try repository.fetchCollections().map { $0.name }, ["Beta"])
    }

    func testCollectionMembershipAndItemMapping() throws {
        let item = makeItem("alpha")
        try repository.insert(item)
        let collection = try repository.insertCollection(name: "Project", createdAt: Date())

        try repository.addItems([item.id, item.id], toCollection: collection.id)
        XCTAssertEqual(try repository.fetch(id: item.id)?.collectionIDs, [collection.id])

        try repository.removeItems([item.id], fromCollection: collection.id)
        XCTAssertEqual(try repository.fetch(id: item.id)?.collectionIDs, [])
    }

    func testDeletingCollectionKeepsItems() throws {
        let item = makeItem("alpha")
        try repository.insert(item)
        let collection = try repository.insertCollection(name: "Project", createdAt: Date())
        try repository.addItems([item.id], toCollection: collection.id)

        try repository.deleteCollection(id: collection.id)

        XCTAssertNotNil(try repository.fetch(id: item.id))
        XCTAssertEqual(try repository.fetch(id: item.id)?.collectionIDs, [])
    }

    func testTagCRUDAndAssignment() throws {
        let tag = try repository.insertTag(name: "Work", normalizedName: "work", colorToken: nil)
        _ = try repository.insertTag(name: "Alpha", normalizedName: "alpha", colorToken: nil)
        XCTAssertEqual(try repository.fetchTags().map { $0.name }, ["Alpha", "Work"])

        let item = makeItem("alpha")
        try repository.insert(item)

        try repository.assignTag(tag.id, itemIDs: [item.id, item.id])
        XCTAssertEqual(try repository.fetch(id: item.id)?.tagIDs, [tag.id])

        try repository.renameTag(id: tag.id, name: "Office", normalizedName: "office")
        XCTAssertEqual(try repository.fetchTags().first(where: { $0.id == tag.id })?.name, "Office")

        try repository.unassignTag(tag.id, itemIDs: [item.id])
        XCTAssertEqual(try repository.fetch(id: item.id)?.tagIDs, [])

        try repository.deleteTag(id: tag.id)
        XCTAssertNil(try repository.fetchTags().first(where: { $0.id == tag.id }))
    }

    func testDeletingEntryCascadesMemberships() throws {
        let item = makeItem("alpha")
        try repository.insert(item)
        let collection = try repository.insertCollection(name: "Project", createdAt: Date())
        let tag = try repository.insertTag(name: "Work", normalizedName: "work", colorToken: nil)
        try repository.addItems([item.id], toCollection: collection.id)
        try repository.assignTag(tag.id, itemIDs: [item.id])

        try repository.delete(id: item.id)

        let collectionRows = try database.query("SELECT COUNT(*) AS count FROM entry_collections") {
            $0.int("count")
        }.first
        let tagRows = try database.query("SELECT COUNT(*) AS count FROM entry_tags") {
            $0.int("count")
        }.first
        XCTAssertEqual(collectionRows, 0)
        XCTAssertEqual(tagRows, 0)
    }

    func testOrganizationLoadsForFetchAllAndSearchCandidates() throws {
        let item = makeItem("alpha")
        try repository.insert(item)
        let collection = try repository.insertCollection(name: "Project", createdAt: Date())
        let tag = try repository.insertTag(name: "Work", normalizedName: "work", colorToken: nil)
        try repository.addItems([item.id], toCollection: collection.id)
        try repository.assignTag(tag.id, itemIDs: [item.id])

        let all = try repository.fetchAll()
        XCTAssertEqual(all.first?.collectionIDs, [collection.id])
        XCTAssertEqual(all.first?.tagIDs, [tag.id])

        var filters = SearchFilters()
        filters.collectionIDs = [collection.id]
        let candidates = try repository.fetchCandidates(filters: filters)
        XCTAssertEqual(candidates.first?.tagIDs, [tag.id])
    }
}
