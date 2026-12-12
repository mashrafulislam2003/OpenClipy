import XCTest
@testable import OpenClipy

final class SensitiveContentDetectorTests: XCTestCase {
    func testPrivateKeyHeaderIsSensitive() {
        let text = "-----BEGIN RSA PRIVATE KEY-----\nabc\n-----END RSA PRIVATE KEY-----"
        XCTAssertTrue(SensitiveContentDetector.looksSensitive(text))
    }

    func testAWSAccessKeyIsSensitive() {
        XCTAssertTrue(SensitiveContentDetector.looksSensitive("AKIA" + "IOSFODNN7EXAMPLE"))
    }

    func testPasswordAssignmentIsSensitive() {
        XCTAssertTrue(SensitiveContentDetector.looksSensitive("password=hunter2hunter2"))
        XCTAssertTrue(SensitiveContentDetector.looksSensitive("PWD: letmein123"))
    }

    func testBearerTokenIsSensitive() {
        XCTAssertTrue(
            SensitiveContentDetector.looksSensitive("Bearer abcdefghijklmnopqrstuvwxyz012345")
        )
    }

    func testProviderTokensAreSensitive() {
        XCTAssertTrue(SensitiveContentDetector.looksSensitive("ghp_" + "0123456789012345678901234567890123"))
        XCTAssertTrue(SensitiveContentDetector.looksSensitive("sk-" + "0123456789abcdefghijklmnop"))
        XCTAssertTrue(SensitiveContentDetector.looksSensitive("xox" + "b-1234567890-abcdefghijklmnop"))
    }

    func testJWTIsSensitive() {
        XCTAssertTrue(
            SensitiveContentDetector.looksSensitive(
                "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U"
            )
        )
    }

    func testHighEntropyTokenIsSensitive() {
        XCTAssertTrue(
            SensitiveContentDetector.looksSensitive("AbC123dEf456GhI789jKl012MnO345pQr678sTu901vWx234yZ")
        )
    }

    func testNormalTextIsNotSensitive() {
        XCTAssertFalse(
            SensitiveContentDetector.looksSensitive("Remember to buy coffee and call the dentist tomorrow.")
        )
    }

    func testEmailAndURLAreNotSensitive() {
        XCTAssertFalse(SensitiveContentDetector.looksSensitive("alice@example.com"))
        XCTAssertFalse(
            SensitiveContentDetector.looksSensitive("https://example.com/some/long/path?query=value")
        )
    }

    func testEmptyTextIsNotSensitive() {
        XCTAssertFalse(SensitiveContentDetector.looksSensitive("   \n  "))
    }

    func testIgnoredPasteboardTypes() {
        XCTAssertTrue(
            SensitiveContentDetector.ignoresPasteboardTypes(["public.utf8-plain-text", "org.nspasteboard.ConcealedType"])
        )
        XCTAssertTrue(
            SensitiveContentDetector.ignoresPasteboardTypes(["com.agilebits.onepassword"])
        )
        XCTAssertFalse(
            SensitiveContentDetector.ignoresPasteboardTypes(["public.utf8-plain-text", "public.html"])
        )
    }
}
