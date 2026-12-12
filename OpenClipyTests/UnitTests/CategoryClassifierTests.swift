import XCTest
@testable import OpenClipy

final class CategoryClassifierTests: XCTestCase {
    private let classifier = CategoryClassifier()

    func testContentTypeCategories() {
        XCTAssertEqual(classifier.classify(contentType: .image, previewText: nil).primary, .image)
        XCTAssertEqual(classifier.classify(contentType: .file, previewText: nil).primary, .file)
        XCTAssertEqual(classifier.classify(contentType: .color, previewText: nil).primary, .color)
        XCTAssertEqual(classifier.classify(contentType: .richText, previewText: nil).primary, .richText)
        XCTAssertEqual(classifier.classify(contentType: .html, previewText: nil).primary, .html)
        XCTAssertEqual(classifier.classify(contentType: .link, previewText: "https://example.com").primary, .link)
    }

    func testUnknownContentTypeIsUncategorized() {
        let classification = classifier.classify(contentType: nil, previewText: nil)
        XCTAssertNil(classification.primary)
        XCTAssertTrue(classification.alternates.isEmpty)
    }

    func testMailtoLinkIsEmailWithLinkAlternate() {
        let classification = classifier.classify(
            contentType: .link,
            previewText: "mailto:hello@example.com"
        )

        XCTAssertEqual(classification.primary, .email)
        XCTAssertEqual(classification.alternates, [.link])
    }

    func testEmailDetection() {
        let classification = classifier.classify(
            contentType: .text,
            previewText: "Write to first.last+tag@example.co.uk"
        )

        XCTAssertEqual(classification.primary, .email)
    }

    func testPhoneDetection() {
        let classification = classifier.classify(
            contentType: .text,
            previewText: "Call +1 (415) 555-0132 tomorrow"
        )

        XCTAssertEqual(classification.primary, .phone)
    }

    func testShortNumbersAreNotPhones() {
        XCTAssertEqual(
            classifier.classify(contentType: .text, previewText: "Order 12345").primary,
            .text
        )
        XCTAssertEqual(
            classifier.classify(contentType: .text, previewText: "2024-01-01").primary,
            .text
        )
    }

    func testURLDetection() {
        let classification = classifier.classify(
            contentType: .text,
            previewText: "See https://example.com/docs for details"
        )

        XCTAssertEqual(classification.primary, .link)
    }

    func testCodeDetection() {
        let code = "func hello() {\n    print(\"hi\")\n    return\n}"
        XCTAssertEqual(
            classifier.classify(contentType: .text, previewText: code).primary,
            .code
        )
    }

    func testProseIsNotClassifiedAsCode() {
        let prose = "The class was fun; we should return to it later."
        XCTAssertEqual(
            classifier.classify(contentType: .text, previewText: prose).primary,
            .text
        )

        let bracesProse = "Use {curly braces} in your notes."
        XCTAssertEqual(
            classifier.classify(contentType: .text, previewText: bracesProse).primary,
            .text
        )
    }

    func testCodeWithURLKeepsCodePrimaryAndListsAlternate() {
        let snippet = "let url = \"https://example.com\"\nfunc fetch() {\n    return url\n}"
        let classification = classifier.classify(contentType: .text, previewText: snippet)

        XCTAssertEqual(classification.primary, .code)
        XCTAssertTrue(classification.alternates.contains(.link))
    }

    func testMultipleDetectionsAreOrderedDeterministically() {
        let text = "Email alice@example.com or call +1 415 555 0132"
        let classification = classifier.classify(contentType: .text, previewText: text)

        XCTAssertEqual(classification.primary, .email)
        XCTAssertEqual(classification.alternates, [.phone])
    }

    func testEmptyTextIsText() {
        XCTAssertEqual(classifier.classify(contentType: .text, previewText: "   ").primary, .text)
    }

    func testClassificationForItemUsesTypeAndPreview() {
        let item = ClipboardItem(
            primaryType: .text,
            previewText: "alice@example.com",
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: []
        )

        XCTAssertEqual(classifier.classification(for: item).primary, .email)
    }
}
