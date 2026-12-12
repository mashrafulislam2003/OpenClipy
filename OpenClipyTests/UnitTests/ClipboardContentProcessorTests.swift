import AppKit
import XCTest
@testable import OpenClipy

final class ClipboardContentProcessorTests: XCTestCase {
    private let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeProcessor(previewLimit: Int = 200) -> ClipboardContentProcessor {
        ClipboardContentProcessor(previewLimit: previewLimit, now: { self.fixedDate })
    }

    private func text(_ value: String) -> ClipboardSnapshotRepresentation {
        ClipboardSnapshotRepresentation(
            pasteboardType: ClipboardTypeDetector.textType,
            data: Data(value.utf8)
        )
    }

    private func html(_ value: String) -> ClipboardSnapshotRepresentation {
        ClipboardSnapshotRepresentation(
            pasteboardType: ClipboardTypeDetector.htmlType,
            data: Data(value.utf8)
        )
    }

    private func rtf(_ value: String) -> ClipboardSnapshotRepresentation? {
        let attributed = NSAttributedString(string: value)
        guard let data = try? attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        ) else {
            return nil
        }
        return ClipboardSnapshotRepresentation(pasteboardType: ClipboardTypeDetector.rtfType, data: data)
    }

    private func image(_ width: Int = 30, _ height: Int = 10) -> ClipboardSnapshotRepresentation? {
        guard let data = TestImageFactory.png(width: width, height: height) else {
            return nil
        }
        return ClipboardSnapshotRepresentation(pasteboardType: ClipboardTypeDetector.pngType, data: data)
    }

    func testPlainTextProcessing() throws {
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [text("hello world")])
        )

        XCTAssertEqual(content.primaryType, .text)
        XCTAssertEqual(content.previewText, "hello world")
        XCTAssertEqual(content.metadata.characterCount, 11)
        XCTAssertEqual(content.metadata.representationCount, 1)
        XCTAssertEqual(content.metadata.byteSize, 11)
        XCTAssertEqual(content.metadata.processedAt, fixedDate)
        XCTAssertNil(content.metadata.imagePixelWidth)
        XCTAssertTrue(content.warnings.isEmpty)
        XCTAssertEqual(content.representations.count, 1)
    }

    func testPreviewTruncation() {
        let content = makeProcessor(previewLimit: 5).process(
            ClipboardSnapshotItem(representations: [text("hello world")])
        )

        XCTAssertEqual(content.previewText, "hello")
        XCTAssertEqual(content.metadata.characterCount, 11)
    }

    func testPlainTextPreviewTakesPriorityOverHTML() {
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [html("<b>rich</b>"), text("plain")])
        )

        XCTAssertEqual(content.primaryType, .html)
        XCTAssertEqual(content.previewText, "plain")
    }

    func testRichTextFallsBackToDerivedPreview() throws {
        let representation = try XCTUnwrap(rtf("Rich text"))
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [representation])
        )

        XCTAssertEqual(content.primaryType, .richText)
        XCTAssertEqual(content.previewText, "Rich text")
    }

    func testHTMLOnlyDerivesPreview() {
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [html("<p>Hello <b>HTML</b></p>")])
        )

        XCTAssertEqual(content.primaryType, .html)
        XCTAssertEqual(content.previewText, "Hello HTML")
    }

    func testImageProcessingProducesMetadataAndThumbnail() throws {
        let representation = try XCTUnwrap(image(60, 20))
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [representation])
        )

        XCTAssertEqual(content.primaryType, .image)
        XCTAssertEqual(content.metadata.imagePixelWidth, 60)
        XCTAssertEqual(content.metadata.imagePixelHeight, 20)
        XCTAssertNotNil(content.thumbnail)
        XCTAssertNil(content.previewText)
    }

    func testURLProcessing() {
        let representation = ClipboardSnapshotRepresentation(
            pasteboardType: ClipboardTypeDetector.urlType,
            data: Data("https://example.com/page".utf8)
        )
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [representation])
        )

        XCTAssertEqual(content.primaryType, .link)
        XCTAssertEqual(content.previewText, "https://example.com/page")
    }

    func testFileReferenceProcessing() throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyProcessorTests-\(UUID().uuidString).txt")
        try Data("x".utf8).write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let representation = ClipboardSnapshotRepresentation(
            pasteboardType: ClipboardTypeDetector.fileType,
            data: Data(fileURL.absoluteString.utf8)
        )
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [representation])
        )

        XCTAssertEqual(content.primaryType, .file)
        XCTAssertEqual(content.metadata.fileReferenceCount, 1)
        XCTAssertEqual(content.previewText, fileURL.lastPathComponent)
    }

    func testColorProcessing() throws {
        let propertyList = try XCTUnwrap(
            NSColor(srgbRed: 0, green: 1, blue: 0, alpha: 1).pasteboardPropertyList(forType: .color)
        )
        let data = try XCTUnwrap(
            propertyList as? Data
                ?? PropertyListSerialization.data(
                    fromPropertyList: propertyList,
                    format: .binary,
                    options: 0
                )
        )
        let representation = ClipboardSnapshotRepresentation(
            pasteboardType: ClipboardTypeDetector.colorType,
            data: data
        )
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [representation])
        )

        XCTAssertEqual(content.primaryType, .color)
        XCTAssertEqual(content.metadata.colorHex, "#00ff00")
        XCTAssertEqual(content.previewText, "#00ff00")
    }

    func testCorruptImageIsReportedButOtherContentSurvives() {
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [
                ClipboardSnapshotRepresentation(
                    pasteboardType: ClipboardTypeDetector.pngType,
                    data: Data([0x00, 0x01])
                ),
                text("still here")
            ])
        )

        XCTAssertEqual(content.warnings, [.unreadableImage])
        XCTAssertEqual(content.primaryType, .image)
        XCTAssertEqual(content.previewText, "still here")
        XCTAssertNil(content.thumbnail)
    }

    func testUnknownTypesProduceNoPreviewOrWarnings() {
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [
                ClipboardSnapshotRepresentation(
                    pasteboardType: "com.example.private",
                    data: Data([0x01])
                )
            ])
        )

        XCTAssertNil(content.primaryType)
        XCTAssertNil(content.previewText)
        XCTAssertTrue(content.warnings.isEmpty)
        XCTAssertEqual(content.metadata.representationCount, 1)
    }

    func testWarningsAreDeduplicated() {
        let corrupt = ClipboardSnapshotRepresentation(
            pasteboardType: ClipboardTypeDetector.tiffType,
            data: Data([0x00])
        )
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [corrupt, corrupt])
        )

        XCTAssertEqual(content.warnings, [.unreadableImage])
    }

    func testCodeSnippetIsProcessedAsText() {
        let code = "func hello() {\n    print(\"hi\")\n}"
        let content = makeProcessor().process(
            ClipboardSnapshotItem(representations: [text(code)])
        )

        XCTAssertEqual(content.primaryType, .text)
        XCTAssertEqual(content.previewText, code)
        XCTAssertEqual(content.metadata.characterCount, code.count)
    }
}
