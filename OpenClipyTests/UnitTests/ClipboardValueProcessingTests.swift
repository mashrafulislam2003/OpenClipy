import AppKit
import XCTest
@testable import OpenClipy

final class ClipboardValueProcessingTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUp() {
        super.setUp()
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyValueTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
    }

    override func tearDown() {
        if let temporaryDirectory = temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        temporaryDirectory = nil
        super.tearDown()
    }

    func testURLExtractionFromPlainString() {
        let url = URLInspector.urls(in: Data("https://example.com/path".utf8)).first
        XCTAssertEqual(url?.absoluteString, "https://example.com/path")
    }

    func testURLExtractionFromPropertyList() throws {
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["https://example.com"],
            format: .binary,
            options: 0
        )
        XCTAssertEqual(URLInspector.urls(in: data).first?.absoluteString, "https://example.com")
    }

    func testURLRejectsStringsWithoutScheme() {
        XCTAssertTrue(URLInspector.urls(in: Data("not a url".utf8)).isEmpty)
    }

    func testFileReferenceInspection() throws {
        let fileURL = temporaryDirectory.appendingPathComponent("note.txt")
        try Data("content".utf8).write(to: fileURL)

        let references = FileReferenceInspector.references(in: Data(fileURL.absoluteString.utf8))
        let reference = try XCTUnwrap(references.first)

        XCTAssertEqual(reference.url, fileURL)
        XCTAssertEqual(reference.displayName, "note.txt")
        XCTAssertTrue(reference.exists)
        XCTAssertFalse(reference.isDirectory)
    }

    func testDirectoryReferenceInspection() {
        let references = FileReferenceInspector.references(in: Data(temporaryDirectory.absoluteString.utf8))
        XCTAssertEqual(references.first?.isDirectory, true)
    }

    func testMissingFileIsReportedAsNotExisting() {
        let missing = temporaryDirectory.appendingPathComponent("missing.txt")
        let references = FileReferenceInspector.references(in: Data(missing.absoluteString.utf8))
        XCTAssertEqual(references.first?.exists, false)
    }

    func testColorInspection() throws {
        let color = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        let propertyList = try XCTUnwrap(color.pasteboardPropertyList(forType: .color))
        let data = try XCTUnwrap(
            propertyList as? Data
                ?? PropertyListSerialization.data(
                    fromPropertyList: propertyList,
                    format: .binary,
                    options: 0
                )
        )

        let info = try XCTUnwrap(ColorInspector.color(from: data))
        XCTAssertEqual(info.hexString, "#ff0000")
        XCTAssertEqual(info.alpha, 1, accuracy: 0.001)
    }

    func testCorruptColorDataIsRejected() {
        XCTAssertNil(ColorInspector.color(from: Data([0x00, 0x01])))
    }
}
