import XCTest

final class AppBundleConfigurationTests: XCTestCase {
    func testHostAppDeclaresHighSierraMinimum() {
        let minimumVersion = Bundle.main.object(forInfoDictionaryKey: "LSMinimumSystemVersion") as? String
        XCTAssertEqual(minimumVersion, "10.13")
    }

    func testHostAppRunsAsMenuBarAgent() {
        let isAgent = Bundle.main.object(forInfoDictionaryKey: "LSUIElement") as? Bool
        XCTAssertEqual(isAgent, true)
    }
}
