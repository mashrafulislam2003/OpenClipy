import AppKit
import XCTest
@testable import OpenClipy

final class ClipboardProcessorIntegrationTests: XCTestCase {
    private var pasteboard: NSPasteboard!

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard(name: NSPasteboard.Name("org.openclipy.processor.\(UUID().uuidString)"))
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
        pasteboard = nil
        super.tearDown()
    }

    private func readAndProcess() throws -> ProcessedClipboardContent {
        let reader = GeneralPasteboardReader(pasteboard: pasteboard)
        let snapshot = try XCTUnwrap(reader.readItem())
        return ClipboardContentProcessor().process(snapshot)
    }

    func testTextAndImagePipeline() throws {
        let item = NSPasteboardItem()
        item.setString("hello", forType: .string)
        item.setData(try XCTUnwrap(TestImageFactory.png(width: 24, height: 16)), forType: .png)

        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([item]))

        let content = try readAndProcess()
        XCTAssertEqual(content.primaryType, .image)
        XCTAssertEqual(content.previewText, "hello")
        XCTAssertEqual(content.metadata.imagePixelWidth, 24)
        XCTAssertNotNil(content.thumbnail)
    }

    func testURLLinkPipeline() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/article"))
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([url as NSURL]))

        let content = try readAndProcess()
        XCTAssertEqual(content.primaryType, .link)
        XCTAssertEqual(content.previewText, "https://example.com/article")
    }

    func testFileReferencePipeline() throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyIntegration-\(UUID().uuidString).txt")
        try Data("x".utf8).write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([fileURL as NSURL]))

        let content = try readAndProcess()
        XCTAssertEqual(content.primaryType, .file)
        XCTAssertEqual(content.metadata.fileReferenceCount, 1)
        XCTAssertEqual(content.previewText, fileURL.lastPathComponent)
    }

    func testColorPipeline() throws {
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)]))

        let content = try readAndProcess()
        XCTAssertEqual(content.primaryType, .color)
        XCTAssertEqual(content.metadata.colorHex, "#ff0000")
    }

    func testRichTextPipeline() throws {
        let attributed = NSAttributedString(string: "Rich pipeline")
        let data = try attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
        let item = NSPasteboardItem()
        item.setData(data, forType: .rtf)

        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([item]))

        let content = try readAndProcess()
        XCTAssertEqual(content.primaryType, .richText)
        XCTAssertEqual(content.previewText, "Rich pipeline")
    }
}
