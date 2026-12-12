import XCTest
@testable import OpenClipy

final class CodeLanguageDetectorTests: XCTestCase {
    func testSwiftSnippet() {
        let code = "func hello() {\n    let name = \"world\"\n    print(name)\n}"
        XCTAssertEqual(CodeLanguageDetector.detect(in: code), .swift)
    }

    func testPythonSnippet() {
        let code = "def hello():\n    print('hi')\n    return None"
        XCTAssertEqual(CodeLanguageDetector.detect(in: code), .python)
    }

    func testJavaScriptSnippet() {
        let code = "const value = 1;\nfunction run() { console.log(value); }"
        XCTAssertEqual(CodeLanguageDetector.detect(in: code), .javascript)
    }

    func testTypeScriptSnippet() {
        let code = "interface User { name: string; age: number }\nexport type Id = string;"
        XCTAssertEqual(CodeLanguageDetector.detect(in: code), .typescript)
    }

    func testJSONSnippet() {
        XCTAssertEqual(CodeLanguageDetector.detect(in: "{\"name\": \"value\", \"count\": 2}"), .json)
    }

    func testShellSnippet() {
        let code = "#!/bin/bash\necho hello\nmkdir -p build"
        XCTAssertEqual(CodeLanguageDetector.detect(in: code), .shell)
    }

    func testSQLSnippet() {
        let code = "SELECT * FROM users WHERE id = 1"
        XCTAssertEqual(CodeLanguageDetector.detect(in: code), .sql)
    }

    func testHTMLSnippet() {
        let code = "<!DOCTYPE html><html><div class=\"row\">Hi</div></html>"
        XCTAssertEqual(CodeLanguageDetector.detect(in: code), .html)
    }

    func testProseIsUnknown() {
        XCTAssertEqual(
            CodeLanguageDetector.detect(in: "The class was fun; we should return later."),
            .unknown
        )
    }

    func testEmptyTextIsUnknown() {
        XCTAssertEqual(CodeLanguageDetector.detect(in: "   "), .unknown)
    }

    func testEveryLanguageHasDisplayName() {
        for language in CodeLanguage.allCases {
            XCTAssertFalse(language.displayName.isEmpty)
        }
    }
}
