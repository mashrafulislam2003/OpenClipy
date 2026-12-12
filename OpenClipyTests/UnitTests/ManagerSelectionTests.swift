import XCTest
@testable import OpenClipy

final class ManagerSelectionTests: XCTestCase {
    private func item(pinned: Bool = false) -> ClipboardItem {
        ClipboardItem(
            primaryType: .text,
            previewText: "item",
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [],
            isPinned: pinned
        )
    }

    func testEmptySelection() {
        let selection = ManagerSelection(items: [])

        XCTAssertTrue(selection.isEmpty)
        XCTAssertFalse(selection.canCopy)
        XCTAssertFalse(selection.canModify)
        XCTAssertFalse(selection.allPinned)
        XCTAssertEqual(selection.summary, "")
        XCTAssertNil(selection.singleItem)
    }

    func testSingleSelectionCanCopy() {
        let entry = item()
        let selection = ManagerSelection(items: [entry])

        XCTAssertTrue(selection.canCopy)
        XCTAssertTrue(selection.canModify)
        XCTAssertEqual(selection.summary, "1 selected")
        XCTAssertEqual(selection.singleItem?.id, entry.id)
    }

    func testMultipleSelectionCannotCopy() {
        let selection = ManagerSelection(items: [item(), item()])

        XCTAssertFalse(selection.canCopy)
        XCTAssertTrue(selection.canModify)
        XCTAssertEqual(selection.summary, "2 selected")
        XCTAssertNil(selection.singleItem)
    }

    func testPinActionTitleDependsOnAllPinnedState() {
        XCTAssertEqual(ManagerSelection(items: [item(pinned: false)]).pinActionTitle, "Pin")
        XCTAssertEqual(ManagerSelection(items: [item(pinned: true)]).pinActionTitle, "Unpin")
        XCTAssertEqual(
            ManagerSelection(items: [item(pinned: true), item(pinned: true)]).pinActionTitle,
            "Unpin"
        )
        XCTAssertEqual(
            ManagerSelection(items: [item(pinned: true), item(pinned: false)]).pinActionTitle,
            "Pin"
        )
    }
}
