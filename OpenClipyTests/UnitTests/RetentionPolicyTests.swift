import XCTest
@testable import OpenClipy

final class RetentionPolicyTests: XCTestCase {
    func testApprovedDefaults() {
        XCTAssertEqual(RetentionPolicy.default.maximumItemCount, 500)
        XCTAssertEqual(RetentionPolicy.default.maximumAge, 7 * 24 * 60 * 60)
        XCTAssertTrue(RetentionPolicy.default.isValid)
    }

    func testValidityRequiresPositiveValues() {
        XCTAssertFalse(RetentionPolicy(maximumItemCount: 0, maximumAge: 60).isValid)
        XCTAssertFalse(RetentionPolicy(maximumItemCount: 10, maximumAge: 0).isValid)
        XCTAssertTrue(RetentionPolicy(maximumItemCount: 1, maximumAge: 1).isValid)
    }

    func testValidatedThrowsForInvalidPolicies() {
        XCTAssertThrowsError(try RetentionPolicy(maximumItemCount: 0, maximumAge: 60).validated()) { error in
            XCTAssertEqual(error as? RetentionPolicyError, .nonPositiveItemCount)
        }
        XCTAssertThrowsError(try RetentionPolicy(maximumItemCount: 10, maximumAge: 0).validated()) { error in
            XCTAssertEqual(error as? RetentionPolicyError, .nonPositiveAge)
        }
        XCTAssertNoThrow(try RetentionPolicy.default.validated())
    }

    func testAgeExceededBoundary() {
        let policy = RetentionPolicy(maximumItemCount: 10, maximumAge: 100)
        let capturedAt = Date(timeIntervalSince1970: 0)

        XCTAssertFalse(policy.isAgeExceeded(for: capturedAt, now: Date(timeIntervalSince1970: 100)))
        XCTAssertTrue(policy.isAgeExceeded(for: capturedAt, now: Date(timeIntervalSince1970: 101)))
    }
}
