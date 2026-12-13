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

    func testEveryCategoryHasATint() {
        for category in ManagerCategory.allCases {
            let tint = AppIcon.categoryTint(for: category)
            XCTAssertGreaterThan(tint.alphaComponent, 0, "Missing tint for \(category)")
        }
    }

    func testPaletteAdaptsToAppearance() {
        guard #available(macOS 10.14, *) else {
            return
        }
        let light = NSAppearance(named: .aqua)
        let dark = NSAppearance(named: .darkAqua)
        XCTAssertNotNil(light)
        XCTAssertNotNil(dark)
        guard let light = light, let dark = dark else {
            return
        }

        XCTAssertNotEqual(
            AppPalette.panelSurface.resolved(for: light),
            AppPalette.panelSurface.resolved(for: dark)
        )
        XCTAssertNotEqual(
            AppPalette.preferredText.resolved(for: light),
            AppPalette.preferredText.resolved(for: dark)
        )
    }

    func testDashboardControlsExposeAccessibilityLabels() {
        let chip = TagChipButton(title: "Work", target: nil, action: nil)
        XCTAssertEqual(chip.accessibilityLabel(), "Work")

        let paste = PrimaryPasteButton()
        XCTAssertEqual(paste.accessibilityLabel(), "Paste into previous app")
    }
}
