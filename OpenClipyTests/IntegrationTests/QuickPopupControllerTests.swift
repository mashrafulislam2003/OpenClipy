import AppKit
import XCTest
@testable import OpenClipy

private final class FakePopupHistory: PopupHistoryProviding {
    var items: [ClipboardItem] = []
    var error: AppError?
    private(set) var clearAllCount = 0

    func recentItems(limit: Int) throws -> [ClipboardItem] {
        if let error = error {
            throw error
        }
        return Array(items.prefix(limit))
    }

    func clearAll() throws {
        if let error = error {
            throw error
        }
        clearAllCount += 1
        items.removeAll()
    }
}

private final class FakePopupSearch: ClipboardSearching {
    var results: [ClipboardItem] = []
    private(set) var queries: [SearchQuery] = []

    func search(_ query: SearchQuery, limit: Int) throws -> [ClipboardItem] {
        queries.append(query)
        return Array(results.prefix(limit))
    }
}

private final class FakePopupSettings: SettingsReading {
    var value = AppSettings.default

    func current() -> AppSettings {
        value
    }
}

private final class FakePopupPaste: ClipboardPasting {
    var restored: [ClipboardItem] = []
    var pasted: [(item: ClipboardItem, target: String?)] = []
    var error: AppError?

    func restore(_ item: ClipboardItem) throws {
        restored.append(item)
    }

    func paste(_ item: ClipboardItem, targetBundleIdentifier: String?) throws {
        if let error = error {
            throw error
        }
        pasted.append((item, targetBundleIdentifier))
    }

    func requestAccessibilityPermission() {}
}

private final class FakePopupActions: PopupItemActioning {
    private(set) var pinned: [(isPinned: Bool, itemID: UUID)] = []
    private(set) var removed: [UUID] = []

    func setPinned(_ isPinned: Bool, for itemID: UUID) throws {
        pinned.append((isPinned, itemID))
    }

    func remove(itemID: UUID) throws {
        removed.append(itemID)
    }
}

private final class FakeItemWriter: ClipboardItemWriting {
    private(set) var written: [ClipboardItem] = []
    var error: Error?

    func write(_ item: ClipboardItem) throws {
        if let error = error {
            throw error
        }
        written.append(item)
    }
}

final class QuickPopupControllerTests: XCTestCase {
    private var history: FakePopupHistory!
    private var writer: FakeItemWriter!
    private var searchService: FakePopupSearch!
    private var pasteService: FakePopupPaste!
    private var itemActions: FakePopupActions!
    private var settings: FakePopupSettings!
    private var logger: RecordingLogger!
    private var controller: QuickPopupController!
    private var directory: URL!

    private func makeItem(_ preview: String, pinned: Bool = false) -> ClipboardItem {
        ClipboardItem(
            primaryType: .text,
            previewText: preview,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp-\(preview)",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.textType,
                    storageKind: .inline,
                    textValue: preview,
                    byteCount: preview.utf8.count
                )
            ],
            isPinned: pinned
        )
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        history = FakePopupHistory()
        writer = FakeItemWriter()
        searchService = FakePopupSearch()
        pasteService = FakePopupPaste()
        itemActions = FakePopupActions()
        settings = FakePopupSettings()
        logger = RecordingLogger()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyPopup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = FileSystemAttachmentStore(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        controller = QuickPopupController(
            history: history,
            search: searchService,
            paste: pasteService,
            actions: itemActions,
            writer: writer,
            attachments: store,
            logger: logger,
            loadQueue: .main,
            settings: settings
        )
    }

    override func tearDownWithError() throws {
        controller?.hide()
        controller = nil
        history = nil
        writer = nil
        searchService = nil
        pasteService = nil
        itemActions = nil
        settings = nil
        logger = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    func testLoadsItemsAndSelectsFirstRow() {
        history.items = [makeItem("one"), makeItem("two")]

        controller.show()
        controller.reloadSynchronously()

        XCTAssertTrue(controller.isVisible)
        XCTAssertEqual(controller.displayedItemCount, 2)
        XCTAssertNil(controller.statusMessage)
    }

    func testEmptyHistoryShowsMessage() {
        controller.show()
        controller.reloadSynchronously()

        XCTAssertEqual(controller.displayedItemCount, 0)
        XCTAssertEqual(
            controller.statusMessage,
            "No clipboard history yet.\nCopy something and it will appear here."
        )
    }

    func testLoadErrorShowsMessage() {
        history.error = .storageFailure(operation: "test")
        controller.show()
        controller.reloadSynchronously()

        XCTAssertEqual(controller.displayedItemCount, 0)
        XCTAssertTrue(controller.statusMessage?.contains("Couldn't load") == true)
    }

    func testRestoreSelectionWritesSelectedItemAndHides() {
        history.items = [makeItem("first"), makeItem("second")]
        controller.show()
        controller.reloadSynchronously()

        controller.selectItem(at: 1)
        controller.restoreSelection()

        XCTAssertEqual(writer.written.count, 1)
        XCTAssertEqual(writer.written.first?.previewText, "second")
        XCTAssertFalse(controller.isVisible)
    }

    func testRestoreFailureKeepsPopupOpenAndReports() {
        history.items = [makeItem("first")]
        writer.error = AppError.clipboardFailure(operation: "test")

        controller.show()
        controller.reloadSynchronously()
        controller.restoreSelection()

        XCTAssertTrue(controller.isVisible)
        XCTAssertTrue(writer.written.isEmpty)
        XCTAssertEqual(controller.statusMessage, "A clipboard operation failed: test.")
    }

    func testHideMakesPopupInvisible() {
        controller.show()
        XCTAssertTrue(controller.isVisible)

        controller.hide()
        XCTAssertFalse(controller.isVisible)
    }

    func testSearchUsesSearchService() {
        history.items = [makeItem("alpha")]
        let matched = makeItem("beta")
        searchService.results = [matched]

        controller.show()
        controller.setSearchText("bet")

        XCTAssertEqual(controller.displayedItemCount, 1)
        XCTAssertEqual(controller.displayedItemIDs, [matched.id])
        XCTAssertEqual(searchService.queries.last?.text, "bet")
    }

    func testSearchEmptyState() {
        history.items = [makeItem("alpha")]
        searchService.results = []

        controller.show()
        controller.setSearchText("zzz")

        XCTAssertEqual(controller.displayedItemCount, 0)
        XCTAssertTrue(controller.statusMessage?.contains("No items match") == true)
    }

    func testClearingSearchRestoresRecentItems() {
        history.items = [makeItem("alpha")]
        searchService.results = [makeItem("beta")]

        controller.show()
        controller.setSearchText("bet")
        XCTAssertEqual(controller.displayedItemCount, 1)

        controller.setSearchText("")
        XCTAssertEqual(controller.displayedItemIDs, history.items.map { $0.id })
    }

    func testClearHistoryEmptiesHistoryAndShowsStatus() {
        history.items = [makeItem("alpha"), makeItem("beta", pinned: true)]

        controller.show()
        controller.reloadSynchronously()
        XCTAssertEqual(controller.displayedItemCount, 2)

        controller.clearHistory(confirming: false)

        XCTAssertEqual(history.clearAllCount, 1)
        XCTAssertEqual(controller.displayedItemCount, 0)
        XCTAssertEqual(controller.statusMessage, "History cleared")
    }

    func testClearHistoryErrorIsShown() {
        history.items = [makeItem("alpha")]
        history.error = .storageFailure(operation: "clear_all")

        controller.show()
        controller.reloadSynchronously()
        controller.clearHistory(confirming: false)

        XCTAssertEqual(controller.statusMessage, "A storage operation failed: clear_all.")
    }

    func testPasteSelectionUsesPasteServiceAndHides() {
        history.items = [makeItem("paste me")]
        controller.show()
        controller.reloadSynchronously()
        controller.selectItem(at: 0)

        controller.pasteSelection()

        XCTAssertEqual(pasteService.pasted.count, 1)
        XCTAssertEqual(pasteService.pasted.first?.item.previewText, "paste me")
        XCTAssertFalse(controller.isVisible)
    }

    func testReturnKeyPastesSelectedItemAndClosesPopup() throws {
        history.items = [makeItem("enter paste")]
        controller.show()
        controller.reloadSynchronously()
        controller.selectItem(at: 0)

        let panel = try XCTUnwrap(controller.windowForTesting as? QuickPopupPanel)
        let returnKey = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            characters: "\r",
            charactersIgnoringModifiers: "\r",
            isARepeat: false,
            keyCode: 36
        ))

        panel.keyDown(with: returnKey)

        XCTAssertEqual(pasteService.pasted.count, 1)
        XCTAssertEqual(pasteService.pasted.first?.item.previewText, "enter paste")
        XCTAssertFalse(controller.isVisible)
    }

    func testEnterInSearchFieldPastesSelectedItem() {
        history.items = [makeItem("search paste")]
        searchService.results = [makeItem("search paste")]

        controller.show()
        controller.setSearchText("search")

        let handled = controller.control(
            NSTextField(),
            textView: NSTextView(),
            doCommandBy: #selector(NSResponder.insertNewline(_:))
        )

        XCTAssertTrue(handled)
        XCTAssertEqual(pasteService.pasted.count, 1)
        XCTAssertEqual(pasteService.pasted.first?.item.previewText, "search paste")
        XCTAssertFalse(controller.isVisible)
    }

    func testPinShortcutTogglesSelectedItem() throws {
        let item = makeItem("pin me")
        history.items = [item]
        controller.show()
        controller.reloadSynchronously()

        let panel = try XCTUnwrap(controller.windowForTesting as? QuickPopupPanel)
        let commandP = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            characters: "p",
            charactersIgnoringModifiers: "p",
            isARepeat: false,
            keyCode: 35
        ))

        panel.keyDown(with: commandP)

        XCTAssertEqual(itemActions.pinned.count, 1)
        XCTAssertEqual(itemActions.pinned.first?.isPinned, true)
        XCTAssertEqual(itemActions.pinned.first?.itemID, item.id)
        XCTAssertEqual(controller.statusMessage, "Pinned")
    }

    func testTogglePinSelectionUnpinsPinnedItem() {
        history.items = [makeItem("pinned item", pinned: true)]
        controller.show()
        controller.reloadSynchronously()

        controller.togglePinSelection()

        XCTAssertEqual(itemActions.pinned.count, 1)
        XCTAssertEqual(itemActions.pinned.first?.isPinned, false)
    }

    func testPasteClosesPopupEvenWhenStayOpenIsConfigured() {
        history.items = [makeItem("paste once")]
        settings.value.popupClosesAfterSelection = false

        controller.show()
        controller.reloadSynchronously()
        controller.selectItem(at: 0)
        controller.pasteSelection()

        XCTAssertEqual(pasteService.pasted.count, 1)
        XCTAssertFalse(controller.isVisible)
    }

    func testPastePermissionErrorIsShown() {
        history.items = [makeItem("paste me")]
        pasteService.error = .permissionDenied(permission: "Accessibility")
        controller.show()
        controller.reloadSynchronously()
        controller.selectItem(at: 0)

        controller.pasteSelection()

        XCTAssertTrue(controller.isVisible)
        XCTAssertTrue(controller.statusMessage?.contains("Permission denied") == true)
    }

    func testPopupRespectsConfiguredItemLimit() {
        history.items = [makeItem("one"), makeItem("two"), makeItem("three")]
        settings.value.popupItemLimit = 2

        controller.show()
        controller.reloadSynchronously()

        XCTAssertEqual(controller.displayedItemCount, 2)
    }

    func testPopupStaysOpenWhenCloseAfterCopyIsDisabled() {
        history.items = [makeItem("stay open")]
        settings.value.popupClosesAfterSelection = false

        controller.show()
        controller.reloadSynchronously()
        controller.selectItem(at: 0)
        controller.restoreSelection()

        XCTAssertTrue(controller.isVisible)
        XCTAssertEqual(controller.statusMessage, "Copied to clipboard")
    }

    func testSelectingOutOfRangeIsIgnored() {
        history.items = [makeItem("only")]
        controller.show()
        controller.reloadSynchronously()

        controller.selectItem(at: 5)
        controller.restoreSelection()

        XCTAssertEqual(writer.written.first?.previewText, "only")
    }

    func testPopupUsesRoundedWindowChrome() throws {
        controller.show()

        let panel = try XCTUnwrap(controller.windowForTesting)
        XCTAssertFalse(panel.isOpaque)
        XCTAssertEqual(panel.backgroundColor.alphaComponent, 0)

        let frameView = try XCTUnwrap(panel.contentView?.superview)
        XCTAssertTrue(frameView.wantsLayer)
        XCTAssertEqual(frameView.layer?.cornerRadius, QuickPopupPanel.cornerRadius)
        XCTAssertEqual(frameView.layer?.masksToBounds, true)

        let contentView = try XCTUnwrap(panel.contentView)
        XCTAssertEqual(contentView.layer?.cornerRadius, QuickPopupPanel.cornerRadius)
        XCTAssertEqual(contentView.layer?.masksToBounds, true)

        let effectView = contentView.subviews.compactMap { $0 as? NSVisualEffectView }.first
        XCTAssertNotNil(effectView)
        XCTAssertEqual(effectView?.layer?.cornerRadius, QuickPopupPanel.cornerRadius)
        XCTAssertEqual(effectView?.layer?.masksToBounds, true)
        XCTAssertNotNil(effectView?.maskImage)
    }
}
