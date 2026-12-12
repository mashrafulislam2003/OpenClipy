import XCTest
@testable import OpenClipy

final class FileSystemAttachmentStoreTests: XCTestCase {
    private var directory: URL!
    private var location: ApplicationStorageLocation!
    private var store: FileSystemAttachmentStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyAttachments-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        location = ApplicationStorageLocation(baseDirectory: directory)
        store = FileSystemAttachmentStore(location: location)
    }

    override func tearDownWithError() throws {
        store = nil
        location = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    func testStoreWritesContentAddressedFile() throws {
        let data = Data("image-bytes".utf8)
        let relativePath = try store.store(data: data, fileExtension: "PNG")

        XCTAssertTrue(relativePath.hasPrefix("Attachments/"))
        XCTAssertTrue(relativePath.hasSuffix(".png"))
        XCTAssertEqual(relativePath.count, "Attachments/".count + 64 + ".png".count)

        let fileURL = directory.appendingPathComponent(relativePath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertEqual(try Data(contentsOf: fileURL), data)
    }

    func testStoredAttachmentIsPrivate() throws {
        let path = try store.store(data: Data("secret".utf8), fileExtension: "bin")
        let attributes = try FileManager.default.attributesOfItem(
            atPath: directory.appendingPathComponent(path).path
        )
        let permissions = attributes[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)
    }

    func testStoreDeduplicatesIdenticalContent() throws {
        let data = Data("same".utf8)
        let first = try store.store(data: data, fileExtension: "png")
        let second = try store.store(data: data, fileExtension: "png")

        XCTAssertEqual(first, second)

        let files = try FileManager.default.contentsOfDirectory(
            at: location.attachmentsDirectory,
            includingPropertiesForKeys: nil
        )
        XCTAssertEqual(files.count, 1)
    }

    func testLoadRoundTrip() throws {
        let data = Data("payload".utf8)
        let path = try store.store(data: data, fileExtension: "dat")

        XCTAssertEqual(try store.load(relativePath: path), data)
    }

    func testLoadMissingFileThrows() {
        XCTAssertThrowsError(try store.load(relativePath: "Attachments/missing.bin")) { error in
            guard case .storageFailure(let operation) = error as? AppError else {
                return XCTFail("Expected storage failure")
            }
            XCTAssertEqual(operation, "attachment_missing")
        }
    }

    func testRemoveDeletesFileAndIsIdempotent() throws {
        let path = try store.store(data: Data("x".utf8), fileExtension: "bin")

        try store.remove(relativePath: path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent(path).path))
        XCTAssertNoThrow(try store.remove(relativePath: path))
    }

    func testTraversalPathsAreRejected() {
        XCTAssertThrowsError(try store.load(relativePath: "../outside.bin"))
        XCTAssertThrowsError(try store.load(relativePath: "/absolute.bin"))
        XCTAssertThrowsError(try store.load(relativePath: ""))
    }

    func testExtensionSanitization() throws {
        let data = Data("value".utf8)
        XCTAssertTrue(try store.store(data: data, fileExtension: "p.n.g").hasSuffix(".png"))
        XCTAssertTrue(try store.store(data: data, fileExtension: "  ").hasSuffix(".bin"))
        XCTAssertTrue(try store.store(data: data, fileExtension: nil).hasSuffix(".bin"))
        XCTAssertTrue(
            try store.store(data: data, fileExtension: "abcdefghijkl").hasSuffix(".abcdefgh")
        )
    }
}
