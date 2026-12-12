import AppKit
import XCTest
@testable import OpenClipy

final class DesignSystemTests: XCTestCase {
    func testRowMetricsArePreserved() {
        XCTAssertEqual(AppMetrics.listRowHeight, 46)
        XCTAssertEqual(AppMetrics.compactRowHeight, 38)
        XCTAssertLessThan(AppMetrics.compactRowHeight, AppMetrics.listRowHeight)
    }

    func testStatusItemImageIsAvailableOnAllSupportedVersions() {
        XCTAssertNotNil(AppIcon.statusItemImage())
    }

    func testSymbolAvailabilityMatchesDeploymentTarget() {
        if #available(macOS 11.0, *) {
            XCTAssertNotNil(AppIcon.symbol("tray.full", description: "All Items"))
        } else {
            XCTAssertNil(AppIcon.symbol("tray.full", description: "All Items"))
        }
    }

    func testCategorySymbolsCoverEveryCategory() {
        for category in ManagerCategory.allCases {
            XCTAssertNotNil(AppIcon.categorySymbol(for: category), "Missing symbol for \(category)")
        }
    }

    func testHoverFillHasTransparency() {
        XCTAssertLessThan(AppColors.hoverFill.alphaComponent, 1.0)
    }
}
