import XCTest
@testable import OpenClipy

final class ManagerCategoryTests: XCTestCase {
    private func item(
        _ preview: String,
        type: ClipboardContentType?,
        pinned: Bool = false,
        categoryKey: String? = nil,
        fileMetadata: ClipboardFileMetadata? = nil,
        isScreenshot: Bool = false,
        notes: String? = nil,
        shortcut: HotKey? = nil
    ) -> ClipboardItem {
        ClipboardItem(
            primaryType: type,
            previewText: preview,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp-\(preview)",
            representations: [],
            isPinned: pinned,
            categoryKey: categoryKey,
            notes: notes,
            fileMetadata: fileMetadata,
            isScreenshot: isScreenshot,
            shortcut: shortcut
        )
    }

    func testTitlesAndContentTypes() {
        XCTAssertEqual(ManagerCategory.all.title, "All")
        XCTAssertEqual(ManagerCategory.screenshots.title, "Screenshots")
        XCTAssertEqual(ManagerCategory.pinned.title, "Pinned")
        XCTAssertEqual(ManagerCategory.images.title, "Images")
        XCTAssertEqual(ManagerCategory.snippets.title, "Snippets")
        XCTAssertNil(ManagerCategory.all.contentType)
        XCTAssertNil(ManagerCategory.pinned.contentType)
        XCTAssertEqual(ManagerCategory.links.contentType, .link)
    }

    func testFilteringByCategory() {
        let items = [
            item("text", type: .text),
            item("image", type: .image),
            item("pinned image", type: .image, pinned: true),
            item("link", type: .link)
        ]

        XCTAssertEqual(ManagerFilter.items(items, in: .all).count, 4)
        XCTAssertEqual(ManagerFilter.items(items, in: .images).count, 2)
        XCTAssertEqual(ManagerFilter.items(items, in: .pinned).count, 1)
        XCTAssertEqual(ManagerFilter.items(items, in: .links).count, 1)
        XCTAssertTrue(ManagerFilter.items(items, in: .colors).isEmpty)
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
        XCTAssertEqual(counts[.images], 1)
        XCTAssertEqual(counts[.email], 0)
    }

    func testAllCategoriesAreListedInStableLinkhivOrder() {
        XCTAssertEqual(
            ManagerCategory.allCases,
            [
                .all, .screenshots, .text, .links, .colors, .email, .phone,
                .images, .videos, .snippets, .folders, .files, .shortcuts,
                .notes, .pinned
            ]
        )
        XCTAssertEqual(ManagerCategory.allCases.count, 15)
    }

    func testPatternCategoriesMatchCategoryKey() {
        let email = item("mail", type: .text, categoryKey: "email")
        let snippet = item("code", type: .text, categoryKey: "code")
        let plain = item("plain", type: .text)

        XCTAssertEqual(ManagerFilter.items([email, snippet, plain], in: .email).count, 1)
        XCTAssertEqual(ManagerFilter.items([email, snippet, plain], in: .snippets).count, 1)
        XCTAssertEqual(ManagerFilter.items([email, snippet, plain], in: .text).count, 1)
    }

    func testPatternCategoriesExcludePlainContent() {
        let plain = item("plain", type: .text)

        XCTAssertTrue(ManagerFilter.items([plain], in: .email).isEmpty)
        XCTAssertTrue(ManagerFilter.items([plain], in: .phone).isEmpty)
    }

    func testLinkhivDerivedCategories() {
        let screenshot = item("shot", type: .image, isScreenshot: true)
        let image = item("image", type: .image)
        let video = item(
            "movie",
            type: .file,
            fileMetadata: ClipboardFileMetadata(
                isDirectory: false,
                fileExtension: "mov",
                byteCount: 10
            )
        )
        let folder = item(
            "folder",
            type: .file,
            fileMetadata: ClipboardFileMetadata(
                isDirectory: true,
                fileExtension: nil,
                byteCount: nil
            )
        )
        let file = item(
            "doc",
            type: .file,
            fileMetadata: ClipboardFileMetadata(
                isDirectory: false,
                fileExtension: "pdf",
                byteCount: 10
            )
        )
        let noted = item("noted", type: .text, notes: "context")
        let shortcut = item("shortcut", type: .text, shortcut: HotKey(keyCode: 9, modifiers: HotKey.command))
        let items = [screenshot, image, video, folder, file, noted, shortcut]

        XCTAssertEqual(ManagerFilter.items(items, in: .screenshots), [screenshot])
        XCTAssertEqual(ManagerFilter.items(items, in: .images), [image])
        XCTAssertEqual(ManagerFilter.items(items, in: .videos), [video])
        XCTAssertEqual(ManagerFilter.items(items, in: .folders), [folder])
        XCTAssertEqual(ManagerFilter.items(items, in: .files), [file])
        XCTAssertEqual(ManagerFilter.items(items, in: .notes), [noted])
        XCTAssertEqual(ManagerFilter.items(items, in: .shortcuts), [shortcut])
    }
}
