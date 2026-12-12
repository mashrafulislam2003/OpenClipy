import XCTest
@testable import OpenClipy

private final class FakeOrganizationStore: OrganizationStoring {
    var collections: [ClipboardCollection] = []
    var tags: [ClipboardTag] = []
    private(set) var addedCollectionItems: [(items: [UUID], collection: UUID)] = []
    private(set) var removedCollectionItems: [(items: [UUID], collection: UUID)] = []
    private(set) var assignedTags: [(items: [UUID], tag: UUID)] = []
    private(set) var unassignedTags: [(items: [UUID], tag: UUID)] = []

    func fetchCollections() throws -> [ClipboardCollection] {
        collections
    }

    func insertCollection(name: String, createdAt: Date) throws -> ClipboardCollection {
        let collection = ClipboardCollection(
            id: UUID(),
            name: name,
            createdAt: createdAt,
            sortOrder: 0
        )
        collections.append(collection)
        return collection
    }

    func renameCollection(id: UUID, name: String) throws {
        guard let index = collections.firstIndex(where: { $0.id == id }) else {
            return
        }
        collections[index] = ClipboardCollection(
            id: id,
            name: name,
            createdAt: collections[index].createdAt,
            sortOrder: collections[index].sortOrder
        )
    }

    func deleteCollection(id: UUID) throws {
        collections.removeAll { $0.id == id }
    }

    func addItems(_ itemIDs: [UUID], toCollection collectionID: UUID) throws {
        addedCollectionItems.append((itemIDs, collectionID))
    }

    func removeItems(_ itemIDs: [UUID], fromCollection collectionID: UUID) throws {
        removedCollectionItems.append((itemIDs, collectionID))
    }

    func fetchTags() throws -> [ClipboardTag] {
        tags
    }

    func insertTag(name: String, normalizedName: String, colorToken: String?) throws -> ClipboardTag {
        let tag = ClipboardTag(
            id: UUID(),
            name: name,
            normalizedName: normalizedName,
            colorToken: colorToken
        )
        tags.append(tag)
        return tag
    }

    func renameTag(id: UUID, name: String, normalizedName: String) throws {
        guard let index = tags.firstIndex(where: { $0.id == id }) else {
            return
        }
        tags[index] = ClipboardTag(
            id: id,
            name: name,
            normalizedName: normalizedName,
            colorToken: tags[index].colorToken
        )
    }

    func deleteTag(id: UUID) throws {
        tags.removeAll { $0.id == id }
    }

    func assignTag(_ tagID: UUID, itemIDs: [UUID]) throws {
        assignedTags.append((itemIDs, tagID))
    }

    func unassignTag(_ tagID: UUID, itemIDs: [UUID]) throws {
        unassignedTags.append((itemIDs, tagID))
    }
}

final class OrganizationServiceTests: XCTestCase {
    private var store: FakeOrganizationStore!
    private var events: EventBus!
    private var service: ClipboardOrganizationService!
    private var eventCount = 0
    private var subscription: EventSubscription?

    override func setUp() {
        super.setUp()
        store = FakeOrganizationStore()
        events = EventBus()
        subscription = events.subscribe { [weak self] event in
            if event == .historyChanged {
                self?.eventCount += 1
            }
        }
        service = ClipboardOrganizationService(
            store: store,
            events: events,
            now: { Date(timeIntervalSince1970: 1_000) }
        )
    }

    override func tearDown() {
        subscription?.cancel()
        subscription = nil
        service = nil
        events = nil
        store = nil
        super.tearDown()
    }

    func testCreateCollectionTrimsAndPublishes() throws {
        let collection = try service.createCollection(named: "  Project  ")

        XCTAssertEqual(collection.name, "Project")
        XCTAssertEqual(try service.collections().count, 1)
        XCTAssertEqual(eventCount, 1)
    }

    func testDuplicateCollectionIsRejectedCaseInsensitively() throws {
        _ = try service.createCollection(named: "Project")

        XCTAssertThrowsError(try service.createCollection(named: "project")) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "duplicate_collection")
        }
    }

    func testInvalidNamesAreRejected() {
        XCTAssertThrowsError(try service.createCollection(named: "   "))
        XCTAssertThrowsError(try service.createTag(named: String(repeating: "a", count: 61)))
    }

    func testRenameCollection() throws {
        let collection = try service.createCollection(named: "Project")
        try service.renameCollection(collection.id, to: "Archive")

        XCTAssertEqual(try service.collections().first?.name, "Archive")
    }

    func testRenameToDuplicateIsRejected() throws {
        _ = try service.createCollection(named: "One")
        let second = try service.createCollection(named: "Two")

        XCTAssertThrowsError(try service.renameCollection(second.id, to: "one"))
    }

    func testDeleteCollection() throws {
        let collection = try service.createCollection(named: "Project")
        try service.deleteCollection(collection.id)

        XCTAssertTrue(try service.collections().isEmpty)
    }

    func testCollectionMembershipForwarding() throws {
        let collection = try service.createCollection(named: "Project")
        let ids = [UUID(), UUID()]

        try service.addItems(ids, toCollection: collection.id)
        try service.removeItems(ids, fromCollection: collection.id)

        XCTAssertEqual(store.addedCollectionItems.first?.collection, collection.id)
        XCTAssertEqual(store.addedCollectionItems.first?.items, ids)
        XCTAssertEqual(store.removedCollectionItems.first?.items, ids)
    }

    func testTagCreationNormalizesNames() throws {
        let tag = try service.createTag(named: "  Work Stuff ")

        XCTAssertEqual(tag.name, "Work Stuff")
        XCTAssertEqual(tag.normalizedName, "work stuff")
        XCTAssertEqual(eventCount, 1)
    }

    func testDuplicateTagIsRejectedByNormalizedName() throws {
        _ = try service.createTag(named: "Work")

        XCTAssertThrowsError(try service.createTag(named: "  work ")) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "duplicate_tag")
        }
    }

    func testRenameTag() throws {
        let tag = try service.createTag(named: "Work")
        try service.renameTag(tag.id, to: "Office")

        XCTAssertEqual(try service.tags().first?.name, "Office")
        XCTAssertEqual(try service.tags().first?.normalizedName, "office")
    }

    func testTagAssignmentForwarding() throws {
        let tag = try service.createTag(named: "Work")
        let ids = [UUID()]

        try service.assignTag(tag.id, toItems: ids)
        try service.unassignTag(tag.id, fromItems: ids)

        XCTAssertEqual(store.assignedTags.first?.tag, tag.id)
        XCTAssertEqual(store.unassignedTags.first?.items, ids)
    }

    func testEmptyAssignmentsAreIgnored() throws {
        let tag = try service.createTag(named: "Work")
        try service.assignTag(tag.id, toItems: [])
        try service.unassignTag(tag.id, fromItems: [])

        XCTAssertTrue(store.assignedTags.isEmpty)
        XCTAssertTrue(store.unassignedTags.isEmpty)
    }
}
