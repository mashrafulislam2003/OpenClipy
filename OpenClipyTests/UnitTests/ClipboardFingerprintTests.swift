import XCTest
@testable import OpenClipy

final class ClipboardFingerprintTests: XCTestCase {
    private func representation(_ type: String, _ value: String) -> ClipboardSnapshotRepresentation {
        ClipboardSnapshotRepresentation(pasteboardType: type, data: Data(value.utf8))
    }

    func testFingerprintIsIndependentOfRepresentationOrder() {
        let first = ClipboardSnapshotItem(representations: [
            representation("public.utf8-plain-text", "hello"),
            representation("public.html", "<b>hello</b>")
        ])
        let second = ClipboardSnapshotItem(representations: [
            representation("public.html", "<b>hello</b>"),
            representation("public.utf8-plain-text", "hello")
        ])

        XCTAssertEqual(ClipboardFingerprint.make(from: first), ClipboardFingerprint.make(from: second))
    }

    func testDifferentContentProducesDifferentFingerprints() {
        let first = ClipboardSnapshotItem(representations: [
            representation("public.utf8-plain-text", "hello")
        ])
        let second = ClipboardSnapshotItem(representations: [
            representation("public.utf8-plain-text", "world")
        ])

        XCTAssertNotEqual(ClipboardFingerprint.make(from: first), ClipboardFingerprint.make(from: second))
    }

    func testPasteboardTypeIsPartOfTheFingerprint() {
        let text = ClipboardSnapshotItem(representations: [
            representation("public.utf8-plain-text", "same")
        ])
        let html = ClipboardSnapshotItem(representations: [
            representation("public.html", "same")
        ])

        XCTAssertNotEqual(ClipboardFingerprint.make(from: text), ClipboardFingerprint.make(from: html))
    }

    func testEmptySnapshotIsStable() {
        let empty = ClipboardSnapshotItem(representations: [])
        XCTAssertEqual(ClipboardFingerprint.make(from: empty), ClipboardFingerprint.make(from: empty))
        XCTAssertEqual(ClipboardFingerprint.make(from: empty).count, 64)
    }
}
