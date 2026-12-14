import XCTest
@testable import OpenClipy

final class PopupFormattingTests: XCTestCase {
    private func item(
        preview: String? = "hello",
        type: ClipboardContentType? = .text,
        pinned: Bool = false,
        capturedAt: TimeInterval = 1_000,
        application: String? = "Example"
    ) -> ClipboardItem {
        ClipboardItem(
            primaryType: type,
            previewText: preview,
            source: ClipboardSource(bundleIdentifier: "com.example", applicationName: application),
            capturedAt: Date(timeIntervalSince1970: capturedAt),
            contentFingerprint: "fp",
            representations: [],
            isPinned: pinned
        )
    }

    func testTypeBadges() {
        XCTAssertEqual(PopupFormatting.badge(for: .text), "TXT")
        XCTAssertEqual(PopupFormatting.badge(for: .richText), "RTF")
        XCTAssertEqual(PopupFormatting.badge(for: .html), "HTM")
        XCTAssertEqual(PopupFormatting.badge(for: .image), "IMG")
        XCTAssertEqual(PopupFormatting.badge(for: .link), "URL")
        XCTAssertEqual(PopupFormatting.badge(for: .file), "FIL")
        XCTAssertEqual(PopupFormatting.badge(for: .color), "CLR")
        XCTAssertEqual(PopupFormatting.badge(for: nil), "?")
    }

    func testTitleUsesPreviewAndReplacesNewlines() {
        let record = PopupFormatting.viewModel(for: item(preview: "line one\nline two"))
        XCTAssertEqual(record.title, "line one line two")
    }

    func testTitleTruncatesLongPreview() {
        let long = String(repeating: "a", count: 200)
        let record = PopupFormatting.viewModel(for: item(preview: long))

        XCTAssertEqual(record.title.count, PopupFormatting.titleLimit + 1)
        XCTAssertTrue(record.title.hasSuffix("…"))
    }

    func testTitleFallsBackForImage() {
        let record = PopupFormatting.viewModel(for: item(preview: nil, type: .image))
        XCTAssertEqual(record.title, "Image")
    }

    func testSubtitleIncludesPinTypeTimeAndApplication() {
        let now = Date(timeIntervalSince1970: 2_000)
        let record = PopupFormatting.viewModel(for: item(pinned: true), now: now)

        XCTAssertTrue(record.subtitle.hasPrefix("Pinned · Text · "))
        XCTAssertTrue(record.subtitle.hasSuffix(" · Example"))
    }

    func testSubtitleOmitsMissingApplication() {
        let record = PopupFormatting.viewModel(for: item(application: nil))
        XCTAssertFalse(record.subtitle.hasSuffix(" · "))
    }

    func testCodeLanguageAppearsInSubtitle() {
        let code = ClipboardItem(
            primaryType: .text,
            previewText: "func hello() {\n    print(\"hi\")\n}",
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [],
            categoryKey: "code"
        )

        let viewModel = PopupFormatting.viewModel(for: code)
        XCTAssertTrue(viewModel.subtitle.contains("Code · Swift"))
    }

    func testRelativeTimestamp() {
        let now = Date(timeIntervalSince1970: 100_000)

        XCTAssertEqual(
            PopupFormatting.relativeTimestamp(from: now.addingTimeInterval(-30), now: now),
            "just now"
        )

        let hourly = PopupFormatting.relativeTimestamp(
            from: now.addingTimeInterval(-3_600),
            now: now
        )
        XCTAssertTrue(hourly.contains("1"))
        XCTAssertTrue(hourly.hasSuffix("ago"))
    }

    func testCardTitleUsesFirstLineAndPreviewUsesRemainder() {
        let record = item(preview: "first line\nsecond line", type: .text)

        XCTAssertEqual(PopupFormatting.cardTitle(for: record), "first line")
        XCTAssertEqual(PopupFormatting.cardPreview(for: record), "second line")
    }

    func testCardImageShowsDimensions() {
        let record = ClipboardItem(
            primaryType: .image,
            previewText: nil,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [],
            imageWidth: 1_920,
            imageHeight: 1_080
        )

        XCTAssertEqual(PopupFormatting.cardTitle(for: record), "Image")
        XCTAssertEqual(PopupFormatting.cardPreview(for: record), "1920 × 1080 px")
    }

    func testCardFileShowsFileName() {
        let record = ClipboardItem(
            primaryType: .file,
            previewText: "/Users/example/Documents/notes.md",
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: []
        )

        XCTAssertEqual(PopupFormatting.cardTitle(for: record), "notes.md")
        XCTAssertEqual(PopupFormatting.cardPreview(for: record), "File reference")
    }

    func testViewModelMappingPreservesOrderAndPin() {
        let records = PopupFormatting.viewModels(
            for: [item(preview: "first"), item(preview: "second", pinned: true)]
        )

        XCTAssertEqual(records.map { $0.title }, ["first", "second"])
        XCTAssertTrue(records[1].isPinned)
        XCTAssertFalse(records[0].isPinned)
    }
}
