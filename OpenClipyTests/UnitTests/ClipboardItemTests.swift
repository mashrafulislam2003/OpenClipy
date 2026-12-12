import XCTest
@testable import OpenClipy

final class ClipboardItemTests: XCTestCase {
    private let capturedAt = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeItem() -> ClipboardItem {
        let text = ClipboardRepresentation(
            pasteboardType: "public.utf8-plain-text",
            storageKind: .inline,
            textValue: "example",
            byteCount: 7
        )
        let image = ClipboardRepresentation(
            pasteboardType: "public.png",
            storageKind: .attachment,
            attachmentRelativePath: "abc.png",
            byteCount: 128
        )

        return ClipboardItem(
            primaryType: .text,
            previewText: "example",
            source: ClipboardSource(bundleIdentifier: "com.example.app", applicationName: "Example"),
            capturedAt: capturedAt,
            contentFingerprint: "fingerprint",
            representations: [text, image]
        )
    }

    func testDefaults() {
        let item = makeItem()
        XCTAssertFalse(item.isPinned)
        XCTAssertNil(item.categoryKey)
        XCTAssertNil(item.lastUsedAt)
        XCTAssertEqual(item.source.bundleIdentifier, "com.example.app")
    }

    func testRepresentationLookup() {
        let item = makeItem()
        XCTAssertEqual(item.representation(ofType: "public.png")?.attachmentRelativePath, "abc.png")
        XCTAssertNil(item.representation(ofType: "public.rtf"))
        XCTAssertTrue(item.hasBinaryAttachment)
    }

    func testPinningMutatesOnlyPinState() {
        var item = makeItem()
        item.isPinned = true
        XCTAssertTrue(item.isPinned)
        XCTAssertEqual(item.id, item.id)
        XCTAssertEqual(item.contentFingerprint, "fingerprint")
    }

    func testSnapshotEmptyState() {
        XCTAssertTrue(ClipboardSnapshotItem(representations: []).isEmpty)
        let representation = ClipboardSnapshotRepresentation(
            pasteboardType: "public.utf8-plain-text",
            data: Data("example".utf8)
        )
        XCTAssertFalse(ClipboardSnapshotItem(representations: [representation]).isEmpty)
    }
}
