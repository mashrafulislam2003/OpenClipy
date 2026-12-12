import XCTest
@testable import OpenClipy

final class StorageIntegrationTests: XCTestCase {
    private var directory: URL!
    private var location: ApplicationStorageLocation!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyStorage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        location = ApplicationStorageLocation(baseDirectory: directory)
    }

    override func tearDownWithError() throws {
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        location = nil
        try super.tearDownWithError()
    }

    func testAttachmentAndRecordLifecycle() throws {
        let stack = try StorageBootstrapper.open(location: location)
        defer { stack.database.close() }

        let imageData = try XCTUnwrap(TestImageFactory.png(width: 32, height: 16))
        let attachmentPath = try stack.attachments.store(data: imageData, fileExtension: "png")

        let item = ClipboardItem(
            primaryType: .image,
            previewText: nil,
            source: ClipboardSource(bundleIdentifier: "com.example.app", applicationName: "Example"),
            capturedAt: Date(timeIntervalSince1970: 500),
            contentFingerprint: "fingerprint",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.pngType,
                    storageKind: .attachment,
                    attachmentRelativePath: attachmentPath,
                    byteCount: imageData.count
                )
            ]
        )

        try stack.repository.insert(item)
        XCTAssertEqual(try stack.repository.count(), 1)

        let fetched = try XCTUnwrap(stack.repository.fetch(id: item.id))
        let representation = try XCTUnwrap(fetched.representations.first)
        XCTAssertEqual(representation.storageKind, .attachment)
        XCTAssertEqual(representation.attachmentRelativePath, attachmentPath)

        let storedData = try stack.attachments.load(relativePath: attachmentPath)
        XCTAssertEqual(storedData, imageData)
        XCTAssertGreaterThan(try stack.maintenance.totalStorageSizeInBytes(), 0)

        XCTAssertEqual(try stack.maintenance.attachmentRelativePaths(), [attachmentPath])
        let removed = try stack.maintenance.removeOrphanedAttachments(referencedRelativePaths: [])
        XCTAssertEqual(removed, [attachmentPath])
        XCTAssertTrue(try stack.maintenance.attachmentRelativePaths().isEmpty)
    }

    func testRecordsSurviveReopeningTheStack() throws {
        var stack = try StorageBootstrapper.open(location: location)
        let item = ClipboardItem(
            primaryType: .text,
            previewText: "persisted",
            capturedAt: Date(timeIntervalSince1970: 600),
            contentFingerprint: "fp",
            representations: []
        )
        try stack.repository.insert(item)

        stack.database.close()
        stack = try StorageBootstrapper.open(location: location)
        defer { stack.database.close() }

        XCTAssertEqual(try stack.repository.count(), 1)
        XCTAssertEqual(try stack.repository.fetch(id: item.id)?.previewText, "persisted")
        XCTAssertEqual(try stack.database.userVersion(), StorageMigrations.latestVersion)
    }

    func testDeletingRecordDoesNotDeleteAttachmentImmediately() throws {
        let stack = try StorageBootstrapper.open(location: location)
        defer { stack.database.close() }

        let attachmentPath = try stack.attachments.store(data: Data("bytes".utf8), fileExtension: "bin")
        let item = ClipboardItem(
            primaryType: .file,
            capturedAt: Date(timeIntervalSince1970: 700),
            contentFingerprint: "fp",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.fileType,
                    storageKind: .attachment,
                    attachmentRelativePath: attachmentPath,
                    byteCount: 5
                )
            ]
        )
        try stack.repository.insert(item)
        try stack.repository.delete(id: item.id)

        XCTAssertEqual(try stack.repository.count(), 0)
        XCTAssertEqual(try stack.maintenance.attachmentRelativePaths(), [attachmentPath])
    }
}
