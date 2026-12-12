import XCTest
@testable import OpenClipy

final class ManagerCategoryTests: XCTestCase {
    private func item(
        _ preview: String,
        type: ClipboardContentType?,
        pinned: Bool = false,
        categoryKey: String? = nil
    ) -> ClipboardItem {
        ClipboardItem(
            primaryType: type,
            previewText: preview,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp-\(preview)",
            representations: [],
            isPinned: pinned,
            categoryKey: categoryKey
        )
    }

    func testTitlesAndContentTypes() {
        XCTAssertEqual(ManagerCategory.all.title, "All Items")
        XCTAssertEqual(ManagerCategory.pinned.title, "Pinned")
        XCTAssertEqual(ManagerCategory.image.title, "Images")
        XCTAssertNil(ManagerCategory.all.contentType)
        XCTAssertNil(ManagerCategory.pinned.contentType)
        XCTAssertEqual(ManagerCategory.link.contentType, .link)
    }

    func testFilteringByCategory() {
        let items = [
            item("text", type: .text),
            item("image", type: .image),
            item("pinned image", type: .image, pinned: true),
            item("link", type: .link)
        ]

        XCTAssertEqual(ManagerFilter.items(items, in: .all).count, 4)
        XCTAssertEqual(ManagerFilter.items(items, in: .image).count, 2)
        XCTAssertEqual(ManagerFilter.items(items, in: .pinned).count, 1)
        XCTAssertEqual(ManagerFilter.items(items, in: .link).count, 1)
        XCTAssertTrue(ManagerFilter.items(items, in: .color).isEmpty)
    }

    func testCounts() {
        let items = [
            item("a", type: .text),
            item("b", type: .text, pinned: true),
            item("c", type: .image)
        ]
        let counts = ManagerFilter.counts(items)

        XCTAssertEqual(counts[.all], 3)
        XCTAssertEqual(counts[.text], 2)
        XCTAssertEqual(counts[.pinned], 1)
        XCTAssertEqual(counts[.image], 1)
        XCTAssertEqual(counts[.html], 0)
        XCTAssertEqual(counts[.email], 0)
    }

    func testAllCategoriesAreListedInStableOrder() {
        XCTAssertEqual(ManagerCategory.allCases.first, .all)
        XCTAssertEqual(ManagerCategory.allCases[1], .pinned)
        XCTAssertEqual(ManagerCategory.allCases.count, 12)
        XCTAssertEqual(ManagerCategory.allCases.suffix(3), [.code, .email, .phone])
    }

    func testPatternCategoriesMatchCategoryKey() {
        let email = item("mail", type: .text, categoryKey: "email")
        let code = item("code", type: .text, categoryKey: "code")
        let plain = item("plain", type: .text)

        XCTAssertEqual(ManagerFilter.items([email, code, plain], in: .email).count, 1)
        XCTAssertEqual(ManagerFilter.items([email, code, plain], in: .code).count, 1)
        XCTAssertEqual(ManagerFilter.items([email, code, plain], in: .text).count, 1)
    }

    func testPatternCategoriesExcludePlainContent() {
        let plain = item("plain", type: .text)

        XCTAssertTrue(ManagerFilter.items([plain], in: .email).isEmpty)
        XCTAssertTrue(ManagerFilter.items([plain], in: .phone).isEmpty)
    }
}
