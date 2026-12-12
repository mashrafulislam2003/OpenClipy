import XCTest
@testable import OpenClipy

final class StorageMaintenanceServiceTests: XCTestCase {
    private var directory: URL!
    private var location: ApplicationStorageLocation!
    private var service: StorageMaintenanceService!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyMaintenance-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        location = ApplicationStorageLocation(baseDirectory: directory)
        try location.createDirectories()
        service = StorageMaintenanceService(location: location)
    }

    override func tearDownWithError() throws {
        service = nil
        location = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    private func createAttachment(named name: String, contents: String = "x") throws -> String {
        let url = location.attachmentsDirectory.appendingPathComponent(name)
        try Data(contents.utf8).write(to: url)
        return "Attachments/\(name)"
    }

    func testListsAttachmentPaths() throws {
        let first = try createAttachment(named: "a.bin")
        let second = try createAttachment(named: "b.bin")

        XCTAssertEqual(try service.attachmentRelativePaths(), [first, second].sorted())
    }

    func testEmptyAttachmentsDirectory() throws {
        XCTAssertTrue(try service.attachmentRelativePaths().isEmpty)
    }

    func testRemovesOnlyOrphanedAttachments() throws {
        let referenced = try createAttachment(named: "keep.bin")
        let orphan = try createAttachment(named: "orphan.bin")

        let removed = try service.removeOrphanedAttachments(referencedRelativePaths: [referenced])

        XCTAssertEqual(removed, [orphan])
        XCTAssertEqual(try service.attachmentRelativePaths(), [referenced])
    }

    func testTotalStorageSizeIncludesFiles() throws {
        _ = try createAttachment(named: "sized.bin", contents: String(repeating: "a", count: 2048))

        XCTAssertGreaterThanOrEqual(try service.totalStorageSizeInBytes(), 2048)
    }

    func testMissingStorageDirectoryReportsZeroSize() {
        let missing = ApplicationStorageLocation(
            baseDirectory: directory.appendingPathComponent("missing")
        )
        XCTAssertEqual(try StorageMaintenanceService(location: missing).totalStorageSizeInBytes(), 0)
    }
}
