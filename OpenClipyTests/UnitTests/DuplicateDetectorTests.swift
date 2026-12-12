import XCTest
@testable import OpenClipy

final class DuplicateDetectorTests: XCTestCase {
    func testConsecutiveDuplicatesAreDetected() {
        let detector = RecentClipboardDuplicateDetector()

        XCTAssertFalse(detector.isDuplicate("a"))
        detector.record("a")
        XCTAssertTrue(detector.isDuplicate("a"))
    }

    func testDefaultCapacityForgetsOlderFingerprints() {
        let detector = RecentClipboardDuplicateDetector()

        detector.record("a")
        detector.record("b")

        XCTAssertTrue(detector.isDuplicate("b"))
        XCTAssertFalse(detector.isDuplicate("a"))
    }

    func testLargerCapacityRetainsRecentFingerprints() {
        let detector = RecentClipboardDuplicateDetector(capacity: 3)

        detector.record("a")
        detector.record("b")
        detector.record("c")

        XCTAssertTrue(detector.isDuplicate("a"))
        XCTAssertTrue(detector.isDuplicate("c"))
    }

    func testRecordingExistingFingerprintMovesItToFront() {
        let detector = RecentClipboardDuplicateDetector(capacity: 2)

        detector.record("a")
        detector.record("b")
        detector.record("a")
        XCTAssertTrue(detector.isDuplicate("b"))

        detector.record("c")
        XCTAssertTrue(detector.isDuplicate("a"))
        XCTAssertFalse(detector.isDuplicate("b"))
    }

    func testCapacityIsAtLeastOne() {
        let detector = RecentClipboardDuplicateDetector(capacity: 0)

        detector.record("a")
        detector.record("b")

        XCTAssertTrue(detector.isDuplicate("b"))
        XCTAssertFalse(detector.isDuplicate("a"))
    }
}
