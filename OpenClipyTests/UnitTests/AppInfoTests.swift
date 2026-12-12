import XCTest
@testable import OpenClipy

final class AppInfoTests: XCTestCase {
    func testVersionDescriptionCombinesVersionAndBuild() {
        let info = AppInfo(name: "OpenClipy", version: "0.1.0", build: "7")
        XCTAssertEqual(info.versionDescription, "Version 0.1.0 (7)")
    }

    func testMainBundleProvidesNonEmptyMetadata() {
        let info = AppInfo.mainBundle()
        XCTAssertFalse(info.name.isEmpty)
        XCTAssertFalse(info.version.isEmpty)
        XCTAssertFalse(info.build.isEmpty)
    }
}
