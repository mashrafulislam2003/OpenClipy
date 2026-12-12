import XCTest
@testable import OpenClipy

final class ClipboardContentTypeTests: XCTestCase {
    func testAllCasesRoundTripThroughRawValue() {
        for type in ClipboardContentType.allCases {
            XCTAssertEqual(ClipboardContentType(rawValue: type.rawValue), type)
            XCTAssertFalse(type.displayName.isEmpty)
        }
    }

    func testTextualTypes() {
        XCTAssertTrue(ClipboardContentType.text.isTextual)
        XCTAssertTrue(ClipboardContentType.richText.isTextual)
        XCTAssertTrue(ClipboardContentType.html.isTextual)
        XCTAssertTrue(ClipboardContentType.link.isTextual)
        XCTAssertFalse(ClipboardContentType.image.isTextual)
        XCTAssertFalse(ClipboardContentType.file.isTextual)
        XCTAssertFalse(ClipboardContentType.color.isTextual)
    }
}
