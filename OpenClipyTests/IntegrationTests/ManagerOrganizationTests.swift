import AppKit
import XCTest
@testable import OpenClipy

final class ManagerOrganizationTests: XCTestCase {
    private var directory: URL!
    private var pasteboard: NSPasteboard!
    private var stack: StorageStack!
    private var history: ClipboardHistoryService!
    private var organization: ClipboardOrganizationService!
    private var controller: ManagerWindowController!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyManagerOrg-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        stack = try StorageBootstrapper.open(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        history = ClipboardHistoryService(
            store: stack.repository,
            attachments: stack.attachments,
            maintenance: stack.maintenance
        )
        organization = ClipboardOrganizationService(store: stack.repository)
        pasteboard = NSPasteboard(name: NSPasteboard.Name("org.openclipy.managerorg.\(UUID().uuidString)"))

        controller = ManagerWindowController(
            history: history,
            writer: GeneralPasteboardWriter(pasteboard: pasteboard, attachments: stack.attachments),
            attachments: stack.attachments,
            logger: RecordingLogger(),
            loadQueue: .main,
            organization: organization
        )
    }

    override func tearDownWithError() throws {
        controller.close()
        controller = nil
        pasteboard.releaseGlobally()
        pasteboard = nil
        stack.database.close()
        organization = nil
        history = nil
        stack = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func record(_ text: String) throws {
        _ = try history.record(snapshot: ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                data: Data(text.utf8)
            )
        ]))
    }

    func testCollectionsAndTagsAppearAndFilter() throws {
        try record("alpha")
        try record("beta")
        let collection = try organization.createCollection(named: "Project")
        let tag = try organization.createTag(named: "Important")

        controller.reloadSynchronously()
        XCTAssertEqual(controller.availableCollections.map { $0.name }, ["Project"])
        XCTAssertEqual(controller.availableTags.map { $0.name }, ["Important"])

        controller.selectItems(at: [0])
        controller.toggleCollection(collection.id)
        controller.toggleTag(tag.id)
        controller.reloadSynchronously()

        controller.selectCollection(collection.id)
        XCTAssertEqual(controller.displayedItemCount, 1)

        controller.selectTag(tag.id)
        XCTAssertEqual(controller.displayedItemCount, 1)

        controller.selectCategory(.all)
        XCTAssertEqual(controller.displayedItemCount, 2)
    }

    func testCreatingCollectionsAndTagsFromManager() throws {
        try record("alpha")
        controller.reloadSynchronously()

        let collection = try controller.createCollection(named: "Archive")
        let tag = try controller.createTag(named: "Later")

        controller.reloadSynchronously()
        XCTAssertTrue(controller.availableCollections.contains { $0.id == collection.id })
        XCTAssertTrue(controller.availableTags.contains { $0.id == tag.id })
    }

    func testRenamingAndDeletingOrganization() throws {
        try record("alpha")
        let collection = try organization.createCollection(named: "Project")
        let tag = try organization.createTag(named: "Work")
        controller.reloadSynchronously()

        try controller.renameCollection(collection.id, to: "Archive")
        try controller.renameTag(tag.id, to: "Office")
        controller.reloadSynchronously()
        XCTAssertEqual(controller.availableCollections.first?.name, "Archive")
        XCTAssertEqual(controller.availableTags.first?.name, "Office")

        try controller.deleteCollection(collection.id)
        try controller.deleteTag(tag.id)
        controller.reloadSynchronously()
        XCTAssertTrue(controller.availableCollections.isEmpty)
        XCTAssertTrue(controller.availableTags.isEmpty)
        XCTAssertEqual(controller.displayedItemCount, 1)
    }

    func testTogglingCollectionAndTagRemovesMembership() throws {
        try record("alpha")
        let collection = try organization.createCollection(named: "Project")
        let tag = try organization.createTag(named: "Work")
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        controller.toggleCollection(collection.id)
        controller.toggleTag(tag.id)
        controller.reloadSynchronously()

        let item = try XCTUnwrap(try stack.repository.fetchAll().first)
        XCTAssertEqual(item.collectionIDs, [collection.id])
        XCTAssertEqual(item.tagIDs, [tag.id])

        controller.selectItems(at: [0])
        controller.toggleCollection(collection.id)
        controller.toggleTag(tag.id)
        controller.reloadSynchronously()

        let cleared = try XCTUnwrap(try stack.repository.fetchAll().first)
        XCTAssertTrue(cleared.collectionIDs.isEmpty)
        XCTAssertTrue(cleared.tagIDs.isEmpty)
    }

    func testOrganizationSubtitlesIncludeCounts() throws {
        try record("alpha")
        let collection = try organization.createCollection(named: "Project")
        let tag = try organization.createTag(named: "Work")
        let item = try XCTUnwrap(try stack.repository.fetchAll().first)
        try organization.addItems([item.id], toCollection: collection.id)
        try organization.assignTag(tag.id, toItems: [item.id])

        let enriched = try XCTUnwrap(try stack.repository.fetchAll().first)
        let viewModel = PopupFormatting.viewModel(for: enriched)

        XCTAssertTrue(viewModel.subtitle.contains("1 collection"))
        XCTAssertTrue(viewModel.subtitle.contains("1 tag"))
    }
}
