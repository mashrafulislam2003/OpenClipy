import AppKit
import XCTest
@testable import OpenClipy

final class MainMenuControllerTests: XCTestCase {
    func testMainMenuContainsStandardMenus() {
        let menu = MainMenuController().buildMainMenu()
        let titles = menu.items.map { $0.title }

        XCTAssertFalse(titles.isEmpty)
        XCTAssertTrue(titles.contains("Edit"))
        XCTAssertTrue(titles.contains("View"))
        XCTAssertTrue(titles.contains("Window"))
        XCTAssertTrue(titles.contains("Help"))
    }

    func testApplicationMenuContainsAboutAndSettingsShortcut() {
        let menu = MainMenuController().buildMainMenu()
        let appMenu = menu.items.first?.submenu

        let about = appMenu?.items.first { $0.title.hasPrefix("About ") }
        XCTAssertNotNil(about)

        let settings = appMenu?.items.first { $0.title == "Settings…" }
        XCTAssertNotNil(settings)
        XCTAssertEqual(settings?.keyEquivalent, ",")
        XCTAssertEqual(settings?.keyEquivalentModifierMask, [.command])

        let quit = appMenu?.items.first { $0.title.hasPrefix("Quit ") }
        XCTAssertNotNil(quit)
        XCTAssertEqual(quit?.keyEquivalent, "q")
    }

    func testEditMenuUsesStandardResponderActions() {
        let menu = MainMenuController().buildMainMenu()
        let edit = menu.items.first { $0.title == "Edit" }?.submenu

        let copy = edit?.items.first { $0.title == "Copy" }
        XCTAssertEqual(copy?.keyEquivalent, "c")
        XCTAssertNil(copy?.target)

        let selectAll = edit?.items.first { $0.title == "Select All" }
        XCTAssertEqual(selectAll?.keyEquivalent, "a")
        XCTAssertNil(selectAll?.target)
    }
}
