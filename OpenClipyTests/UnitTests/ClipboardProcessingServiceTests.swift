import XCTest
@testable import OpenClipy

final class ClipboardProcessingServiceTests: XCTestCase {
    private func snapshot(_ value: String) -> ClipboardSnapshotItem {
        ClipboardSnapshotItem(representations: [
            ClipboardSnapshotRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                data: Data(value.utf8)
            )
        ])
    }

    func testFirstSnapshotIsProcessed() {
        let service = ClipboardContentProcessingService()
        guard case .processed(let content) = service.process(snapshot("one")) else {
            return XCTFail("Expected processed outcome")
        }
        XCTAssertEqual(content.previewText, "one")
    }

    func testRepeatedSnapshotIsSuppressed() {
        let service = ClipboardContentProcessingService()

        guard case .processed = service.process(snapshot("one")) else {
            return XCTFail("Expected processed outcome")
        }
        XCTAssertEqual(service.process(snapshot("one")), .duplicate)
    }

    func testDifferentContentIsProcessedAgain() {
        let service = ClipboardContentProcessingService()

        guard case .processed = service.process(snapshot("one")) else {
            return XCTFail("Expected processed outcome")
        }
        guard case .processed(let content) = service.process(snapshot("two")) else {
            return XCTFail("Expected processed outcome")
        }
        XCTAssertEqual(content.previewText, "two")
    }

    func testEmptySnapshotIsNotProcessed() {
        let service = ClipboardContentProcessingService()
        XCTAssertEqual(
            service.process(ClipboardSnapshotItem(representations: [])),
            .empty
        )
    }
}
