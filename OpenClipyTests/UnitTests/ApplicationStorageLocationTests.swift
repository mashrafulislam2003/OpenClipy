import XCTest
@testable import OpenClipy

final class ApplicationStorageLocationTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUp() {
        super.setUp()
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        if let temporaryDirectory = temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        temporaryDirectory = nil
        super.tearDown()
    }

    func testExpectedChildPaths() {
        let location = ApplicationStorageLocation(baseDirectory: temporaryDirectory)
        let base = temporaryDirectory.standardizedFileURL

        XCTAssertEqual(location.databaseURL.lastPathComponent, "OpenClipy.sqlite")
        XCTAssertEqual(location.databaseURL.deletingLastPathComponent(), base)
        XCTAssertEqual(location.attachmentsDirectory.lastPathComponent, "Attachments")
        XCTAssertEqual(location.thumbnailsDirectory.lastPathComponent, "Thumbnails")
        XCTAssertEqual(location.exportsDirectory.lastPathComponent, "Exports")
    }

    func testCreateDirectoriesIsIdempotent() throws {
        let location = ApplicationStorageLocation(baseDirectory: temporaryDirectory)
        try location.createDirectories()
        try location.createDirectories()

        var isDirectory: ObjCBool = false
        for url in [
            location.baseDirectory,
            location.attachmentsDirectory,
            location.thumbnailsDirectory,
            location.exportsDirectory
        ] {
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
                "Expected directory at \(url.path)"
            )
            XCTAssertTrue(isDirectory.boolValue)
        }
    }

    func testDirectoriesArePrivate() throws {
        let location = ApplicationStorageLocation(baseDirectory: temporaryDirectory)
        try location.createDirectories()

        for url in [location.baseDirectory, location.attachmentsDirectory] {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            let permissions = attributes[.posixPermissions] as? NSNumber
            XCTAssertEqual(permissions?.intValue, 0o700)
        }
    }

    func testApplicationSupportUsesIdentifierAsSubdirectory() throws {
        let location = try ApplicationStorageLocation.applicationSupport(
            applicationIdentifier: "org.openclipy.tests"
        )
        XCTAssertEqual(location.baseDirectory.lastPathComponent, "org.openclipy.tests")
        XCTAssertTrue(location.baseDirectory.path.contains("Application Support"))
    }
}
