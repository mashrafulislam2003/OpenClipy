import AppKit
import XCTest
@testable import OpenClipy

private struct FixedSourceProvider: ClipboardSourceProviding {
    let source: ClipboardSource

    func currentSource() -> ClipboardSource {
        source
    }
}

final class PasteboardReaderTests: XCTestCase {
    private var pasteboard: NSPasteboard!
    private var reader: GeneralPasteboardReader!

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard(name: NSPasteboard.Name("org.openclipy.tests.\(UUID().uuidString)"))
        reader = GeneralPasteboardReader(
            pasteboard: pasteboard,
            sourceProvider: FixedSourceProvider(
                source: ClipboardSource(bundleIdentifier: "com.example.app", applicationName: "Example")
            )
        )
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
        pasteboard = nil
        reader = nil
        super.tearDown()
    }

    func testReadsPlainTextAndTracksChangeCount() throws {
        let before = reader.currentChangeCount()
        pasteboard.clearContents()
        XCTAssertNotEqual(reader.currentChangeCount(), before)

        XCTAssertTrue(pasteboard.setString("hello", forType: .string))

        let snapshot = try XCTUnwrap(reader.readItem())
        XCTAssertEqual(snapshot.source.bundleIdentifier, "com.example.app")
        XCTAssertEqual(snapshot.representations.count, 1)

        let representation = try XCTUnwrap(
            snapshot.representations.first { $0.pasteboardType == ClipboardTypeDetector.textType }
        )
        XCTAssertEqual(String(data: representation.data, encoding: .utf8), "hello")
    }

    func testReadsMultipleRepresentationsInOneSnapshot() throws {
        let item = NSPasteboardItem()
        item.setString("hello", forType: .string)
        item.setData(Data([0x89, 0x50, 0x4E, 0x47]), forType: .png)

        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([item]))

        let snapshot = try XCTUnwrap(reader.readItem())
        let types = snapshot.representations.map { $0.pasteboardType }

        XCTAssertTrue(types.contains(ClipboardTypeDetector.textType))
        XCTAssertTrue(types.contains(ClipboardTypeDetector.pngType))
        XCTAssertEqual(types, types.sorted())
    }

    func testEmptyPasteboardReturnsNil() throws {
        pasteboard.clearContents()
        XCTAssertNil(try reader.readItem())
    }

    func testSnapshotDetectsPrimaryType() throws {
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.setString("hello", forType: .string))

        let snapshot = try XCTUnwrap(reader.readItem())
        XCTAssertEqual(ClipboardTypeDetector().type(for: snapshot), .text)
    }
}
