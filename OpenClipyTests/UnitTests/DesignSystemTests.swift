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

    func testSymbolImagesAreAvailableOnAllSupportedVersions() {
        let image = AppIcon.symbol("square.grid.2x2.fill", description: "All Items")
        XCTAssertNotNil(image)
        XCTAssertEqual(image?.accessibilityDescription, "All Items")
        XCTAssertNotNil(AppIcon.symbol("magnifyingglass", description: "Search"))
        XCTAssertNil(AppIcon.symbol("tray.full", description: "All Items"))
    }

    func testCategorySymbolsCoverEveryCategory() {
        for category in ManagerCategory.allCases {
            let name = AppIcon.categorySymbol(for: category)
            XCTAssertNotNil(name, "Missing symbol for \(category)")
            XCTAssertNotNil(
                AppIcon.symbol(name ?? "", description: category.title),
                "Missing drawn icon for \(category)"
            )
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
