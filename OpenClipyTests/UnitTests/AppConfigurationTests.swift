import XCTest
@testable import OpenClipy

final class AppConfigurationTests: XCTestCase {
    func testInitializerStoresProvidedValues() {
        let location = ApplicationStorageLocation(
            baseDirectory: URL(fileURLWithPath: "/tmp/OpenClipyConfigurationTests")
        )
        let info = AppInfo(name: "OpenClipy", version: "0.1.0", build: "1")

        let configuration = AppConfiguration(
            info: info,
            bundleIdentifier: "org.openclipy.OpenClipy",
            storageLocation: location
        )

        XCTAssertEqual(configuration.info, info)
        XCTAssertEqual(configuration.bundleIdentifier, "org.openclipy.OpenClipy")
        XCTAssertEqual(configuration.storageLocation, location)
        XCTAssertEqual(configuration.retentionPolicy, .default)
    }

    func testLiveConfigurationResolvesMetadataAndStorage() throws {
        let configuration = try AppConfiguration.live()

        XCTAssertFalse(configuration.bundleIdentifier.isEmpty)
        XCTAssertFalse(configuration.info.version.isEmpty)
        XCTAssertEqual(configuration.storageLocation.baseDirectory.lastPathComponent, configuration.bundleIdentifier)
        XCTAssertEqual(configuration.retentionPolicy.maximumItemCount, 500)
    }
}
