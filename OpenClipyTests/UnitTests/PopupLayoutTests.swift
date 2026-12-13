import XCTest
@testable import OpenClipy

final class PopupLayoutTests: XCTestCase {
    func testDefaultIslandSizeAndTopInset() {
        XCTAssertEqual(PopupLayout.defaultSize.width, AppMetrics.islandWidth)
        XCTAssertEqual(PopupLayout.defaultSize.height, AppMetrics.islandHeight)
        XCTAssertEqual(PopupLayout.defaultTopInset, 12)
    }

    func testCentersHorizontallyAndInsetsFromTop() {
        let frame = PopupLayout.frame(
            inVisibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            size: CGSize(width: 560, height: 440),
            topInset: 80
        )

        XCTAssertEqual(frame.origin.x, 440)
        XCTAssertEqual(frame.origin.y, 380)
        XCTAssertEqual(frame.size, CGSize(width: 560, height: 440))
    }

    func testShrinksToFitSmallScreen() {
        let frame = PopupLayout.frame(
            inVisibleFrame: CGRect(x: 0, y: 0, width: 400, height: 300),
            size: CGSize(width: 560, height: 440),
            topInset: 80
        )

        XCTAssertEqual(frame.size, CGSize(width: 400, height: 300))
        XCTAssertEqual(frame.origin, .zero)
    }

    func testRespectsZeroInset() {
        let frame = PopupLayout.frame(
            inVisibleFrame: CGRect(x: 100, y: 50, width: 1_000, height: 700),
            size: CGSize(width: 500, height: 400),
            topInset: 0
        )

        XCTAssertEqual(frame.origin.x, 350)
        XCTAssertEqual(frame.origin.y, 350)
    }
}
