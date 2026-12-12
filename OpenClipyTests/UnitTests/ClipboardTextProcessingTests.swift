import AppKit
import XCTest
@testable import OpenClipy

final class ClipboardTextProcessingTests: XCTestCase {
    func testDecodeUTF8AndUTF16() {
        XCTAssertEqual(TextDecoder.decode(Data("hello".utf8)), "hello")

        let utf16 = "hello".data(using: .utf16)
        XCTAssertEqual(TextDecoder.decode(utf16 ?? Data()), "hello")
    }

    func testDecodeRejectsInvalidData() {
        XCTAssertNil(TextDecoder.decode(Data([0xFF])))
    }

    func testHTMLExtractionStripsTagsAndDecodesEntities() {
        let html = "<p>Hello <b>world</b> &amp; friends&nbsp;!</p>"
        XCTAssertEqual(HTMLTextExtractor.plainText(from: html), "Hello world & friends !")
    }

    func testHTMLExtractionIgnoresScriptAndStyleContent() {
        let html = """
        <style>body { color: red; }</style><script>alert("no")</script><p>Visible</p>
        """
        XCTAssertEqual(HTMLTextExtractor.plainText(from: html), "Visible")
    }

    func testHTMLExtractionDecodesNumericEntities() {
        XCTAssertEqual(HTMLTextExtractor.plainText(from: "&#65;&#66;"), "AB")
    }

    func testHTMLExtractionCollapsesWhitespace() {
        XCTAssertEqual(HTMLTextExtractor.plainText(from: "<p>one\n\n   two</p>"), "one two")
    }

    func testRichTextExtraction() throws {
        let attributed = NSAttributedString(
            string: "Hello RTF",
            attributes: [.font: NSFont.systemFont(ofSize: 12)]
        )
        let data = try attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )

        XCTAssertEqual(RichTextExtractor.plainText(from: data), "Hello RTF")
    }

    func testRichTextExtractionRejectsGarbage() {
        XCTAssertNil(RichTextExtractor.plainText(from: Data("not rtf".utf8)))
    }
}
