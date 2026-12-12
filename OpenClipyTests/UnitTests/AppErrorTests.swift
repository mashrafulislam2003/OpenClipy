import XCTest
@testable import OpenClipy

final class AppErrorTests: XCTestCase {
    func testEveryCaseHasDescriptionAndRecoverySuggestion() {
        let errors: [AppError] = [
            .storageFailure(operation: "create_directory"),
            .clipboardFailure(operation: "read_pasteboard"),
            .configurationFailure(missingKey: "CFBundleIdentifier"),
            .permissionDenied(permission: "Accessibility"),
            .featureUnavailable(feature: "synthetic_paste")
        ]

        for error in errors {
            let description = error.errorDescription ?? ""
            XCTAssertFalse(description.isEmpty, "Missing description for \(error)")
            XCTAssertFalse((error.recoverySuggestion ?? "").isEmpty)
            XCTAssertFalse(error.description.isEmpty)
        }
    }

    func testEquality() {
        XCTAssertEqual(
            AppError.storageFailure(operation: "setup"),
            AppError.storageFailure(operation: "setup")
        )
        XCTAssertNotEqual(
            AppError.storageFailure(operation: "setup"),
            AppError.clipboardFailure(operation: "setup")
        )
    }
}
