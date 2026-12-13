import XCTest
@testable import OpenClipy

final class ClipboardTypeDetectorTests: XCTestCase {
    private let detector = ClipboardTypeDetector()

    private func snapshot(_ types: [String], text: String? = nil) -> ClipboardSnapshotItem {
        var representations = types.map { type in
            let data = type == ClipboardTypeDetector.textType
                ? Data((text ?? "data").utf8)
                : Data("data".utf8)
            return ClipboardSnapshotRepresentation(pasteboardType: type, data: data)
        }
        if let text = text, !types.contains(ClipboardTypeDetector.textType) {
            representations.append(
                ClipboardSnapshotRepresentation(
                    pasteboardType: ClipboardTypeDetector.textType,
                    data: Data(text.utf8)
                )
            )
        }
        return ClipboardSnapshotItem(representations: representations)
    }

    func testFileTakesPriorityOverURL() {
        XCTAssertEqual(detector.type(for: snapshot(["public.file-url", "public.url"])), .file)
    }

    func testTypePriority() {
        XCTAssertEqual(detector.type(for: snapshot(["public.url"])), .link)
        XCTAssertEqual(detector.type(for: snapshot(["public.html"])), .html)
        XCTAssertEqual(detector.type(for: snapshot(["public.rtf"])), .richText)
        XCTAssertEqual(detector.type(for: snapshot(["public.png"])), .image)
        XCTAssertEqual(detector.type(for: snapshot(["public.tiff"])), .image)
        XCTAssertEqual(detector.type(for: snapshot(["com.apple.cocoa.pasteboard.color"])), .color)
        XCTAssertEqual(detector.type(for: snapshot(["public.utf8-plain-text"])), .text)
    }

    func testUnknownTypesReturnNil() {
        XCTAssertNil(detector.type(for: snapshot(["com.example.custom"])))
        XCTAssertNil(detector.type(for: snapshot([])))
    }

    func testPreviewUsesPlainText() {
        XCTAssertEqual(detector.previewText(for: snapshot(["public.utf8-plain-text"], text: "hello")), "hello")
    }

    func testPreviewTruncatesByCharacter() {
        let preview = detector.previewText(
            for: snapshot(["public.utf8-plain-text"], text: "héllo world"),
            limit: 2
        )
        XCTAssertEqual(preview, "hé")
    }

    func testPreviewIsNilWithoutText() {
        XCTAssertNil(detector.previewText(for: snapshot(["public.rtf"])))
    }
}
