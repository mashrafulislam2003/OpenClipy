import AppKit
import XCTest
@testable import OpenClipy

private final class FakeManagerHistory: ManagerHistoryProviding {
    var items: [ClipboardItem] = []
    var error: AppError?

    func allItems() throws -> [ClipboardItem] {
        if let error = error {
            throw error
        }
        return items
    }

    func setPinned(_ isPinned: Bool, for id: UUID) throws {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            throw AppError.storageFailure(operation: "entry_not_found")
        }
        let item = items[index]
        items[index] = ClipboardItem(
            id: item.id,
            primaryType: item.primaryType,
            previewText: item.previewText,
            source: item.source,
            capturedAt: item.capturedAt,
            contentFingerprint: item.contentFingerprint,
            representations: item.representations,
            isPinned: isPinned,
            categoryKey: item.categoryKey,
            lastUsedAt: item.lastUsedAt,
            collectionIDs: item.collectionIDs,
            tagIDs: item.tagIDs,
            notes: item.notes,
            imageWidth: item.imageWidth,
            imageHeight: item.imageHeight,
            fileMetadata: item.fileMetadata,
            isScreenshot: item.isScreenshot,
            shortcut: item.shortcut
        )
    }

    func setNotes(_ notes: String?, for id: UUID) throws {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            return
        }
        items[index].notes = notes
    }

    func setShortcut(_ shortcut: HotKey?, for id: UUID) throws {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            return
        }
        items[index].shortcut = shortcut
    }

    func remove(id: UUID) throws {
        items.removeAll { $0.id == id }
    }

    func remove(ids: [UUID]) throws {
        items.removeAll { ids.contains($0.id) }
    }

    func clearAll() throws {
        items.removeAll()
    }

    func setCategory(_ categoryKey: String?, for ids: [UUID]) throws {
        for index in items.indices where ids.contains(items[index].id) {
            let item = items[index]
            items[index] = ClipboardItem(
                id: item.id,
                primaryType: item.primaryType,
                previewText: item.previewText,
                source: item.source,
                capturedAt: item.capturedAt,
                contentFingerprint: item.contentFingerprint,
                representations: item.representations,
                isPinned: item.isPinned,
                categoryKey: categoryKey,
                lastUsedAt: item.lastUsedAt,
                collectionIDs: item.collectionIDs,
                tagIDs: item.tagIDs,
                notes: item.notes,
                imageWidth: item.imageWidth,
                imageHeight: item.imageHeight,
                fileMetadata: item.fileMetadata,
                isScreenshot: item.isScreenshot,
                shortcut: item.shortcut
            )
        }
    }

    func editText(_ text: String, for id: UUID) throws -> ClipboardItem {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            throw AppError.storageFailure(operation: "entry_not_found")
        }

        let item = items[index]
        var representations = item.representations
        if let repIndex = representations.firstIndex(where: {
            $0.pasteboardType == ClipboardTypeDetector.textType && $0.storageKind == .inline
        }) {
            let rep = representations[repIndex]
            representations[repIndex] = ClipboardRepresentation(
                id: rep.id,
                pasteboardType: rep.pasteboardType,
                storageKind: .inline,
                textValue: text,
                byteCount: text.utf8.count
            )
        }

        let updated = ClipboardItem(
            id: item.id,
            primaryType: .text,
            previewText: String(text.prefix(200)),
            source: item.source,
            capturedAt: item.capturedAt,
            contentFingerprint: item.contentFingerprint,
            representations: representations,
            isPinned: item.isPinned,
            categoryKey: item.categoryKey,
            lastUsedAt: item.lastUsedAt,
            collectionIDs: item.collectionIDs,
            tagIDs: item.tagIDs,
            notes: item.notes,
            imageWidth: item.imageWidth,
            imageHeight: item.imageHeight,
            fileMetadata: item.fileMetadata,
            isScreenshot: item.isScreenshot,
            shortcut: item.shortcut
        )
        items[index] = updated
        return updated
    }
}

private final class FakeQuickActions: QuickActionProviding {
    private(set) var copiedTexts: [String] = []
    private(set) var opened: [URL] = []
    private(set) var revealed: [URL] = []
    private(set) var images: [UUID] = []
    private(set) var colors: [(ColorInfo, ColorCopyFormat)] = []

    func copyPlainText(_ text: String) throws {
        copiedTexts.append(text)
    }

    func openURL(_ url: URL) {
        opened.append(url)
    }

    func revealFile(_ url: URL) {
        revealed.append(url)
    }

    func copyImageAsPNG(_ item: ClipboardItem) throws {
        images.append(item.id)
    }

    func copyColor(_ info: ColorInfo, format: ColorCopyFormat) throws {
        colors.append((info, format))
    }
}

private final class FakeDisplaySettings: SettingsReading {
    var value = AppSettings.default

    func current() -> AppSettings {
        value
    }
}

private final class FakeShortcutConfiguration: ShortcutConfiguring {
    var hotKeys: [ShortcutAction: HotKey] = [
        .showPopup: ShortcutAction.showPopup.defaultHotKey,
        .showManager: ShortcutAction.showManager.defaultHotKey
    ]
    private(set) var updates: [(HotKey, ShortcutAction)] = []
    var error: Error?

    func currentHotKey(for action: ShortcutAction) -> HotKey {
        hotKeys[action] ?? action.defaultHotKey
    }

    func updateShortcut(_ hotKey: HotKey, for action: ShortcutAction) throws {
        if let error = error {
            throw error
        }
        updates.append((hotKey, action))
        hotKeys[action] = hotKey
    }

    func resetShortcuts() throws {
        updates.removeAll()
    }
}

private final class FakeHistorySettings: HistorySettingsProviding {
    var settings: HistorySettings = .default

    func currentSettings() -> HistorySettings {
        settings
    }

    func updateSettings(_ settings: HistorySettings) throws {
        self.settings = settings
    }
}

private final class FakeManagerPaste: ClipboardPasting {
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

private final class FakeManagerWriter: ClipboardItemWriting {
    private(set) var written: [ClipboardItem] = []
    var error: Error?

    func write(_ item: ClipboardItem) throws {
        if let error = error {
            throw error
        }
        written.append(item)
    }
}

final class ManagerWindowControllerTests: XCTestCase {
    private var history: FakeManagerHistory!
    private var writer: FakeManagerWriter!
    private var pasteService: FakeManagerPaste!
    private var quickActions: FakeQuickActions!
    private var historySettings: FakeHistorySettings!
    private var shortcutConfiguration: FakeShortcutConfiguration!
    private var displaySettings: FakeDisplaySettings!
    private var controller: ManagerWindowController!
    private var directory: URL!

    private func makeItem(
        _ preview: String,
        type: ClipboardContentType = .text,
        pinned: Bool = false,
        capturedAt: TimeInterval = 0,
        bundleIdentifier: String? = nil,
        application: String? = nil,
        categoryKey: String? = nil
    ) -> ClipboardItem {
        ClipboardItem(
            primaryType: type,
            previewText: preview,
            source: ClipboardSource(
                bundleIdentifier: bundleIdentifier,
                applicationName: application
            ),
            capturedAt: Date(timeIntervalSince1970: capturedAt),
            contentFingerprint: "fp-\(preview)",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.textType,
                    storageKind: .inline,
                    textValue: preview,
                    byteCount: preview.utf8.count
                )
            ],
            isPinned: pinned,
            categoryKey: categoryKey
        )
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        history = FakeManagerHistory()
        writer = FakeManagerWriter()
        pasteService = FakeManagerPaste()
        quickActions = FakeQuickActions()
        historySettings = FakeHistorySettings()
        shortcutConfiguration = FakeShortcutConfiguration()
        displaySettings = FakeDisplaySettings()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyManager-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let attachments = FileSystemAttachmentStore(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        controller = ManagerWindowController(
            history: history,
            writer: writer,
            attachments: attachments,
            logger: RecordingLogger(),
            loadQueue: .main,
            paste: pasteService,
            quickActions: quickActions,
            historySettings: historySettings,
            shortcuts: shortcutConfiguration,
            settings: displaySettings
        )
    }

    override func tearDownWithError() throws {
        controller.close()
        controller = nil
        history = nil
        writer = nil
        pasteService = nil
        quickActions = nil
        historySettings = nil
        shortcutConfiguration = nil
        displaySettings = nil
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        try super.tearDownWithError()
    }

    func testLoadsAllItems() {
        history.items = [makeItem("one"), makeItem("two")]
        controller.reloadSynchronously()

        XCTAssertEqual(controller.displayedItemCount, 2)
        XCTAssertEqual(controller.displayedCategory, .all)
        XCTAssertNil(controller.statusMessage)
    }

    func testCategoryFiltering() {
        history.items = [
            makeItem("text"),
            makeItem("image", type: .image),
            makeItem("pinned", type: .text, pinned: true)
        ]
        controller.reloadSynchronously()

        controller.selectCategory(.images)
        XCTAssertEqual(controller.displayedItemCount, 1)

        controller.selectCategory(.pinned)
        XCTAssertEqual(controller.displayedItemCount, 1)

        controller.selectCategory(.all)
        XCTAssertEqual(controller.displayedItemCount, 3)
    }

    func testEmptyStateMessage() {
        controller.reloadSynchronously()

        XCTAssertEqual(controller.displayedItemCount, 0)
        XCTAssertTrue(controller.statusMessage?.contains("No clipboard history") == true)
    }

    func testErrorStateMessage() {
        history.error = .storageFailure(operation: "test")
        controller.reloadSynchronously()

        XCTAssertEqual(controller.displayedItemCount, 0)
        XCTAssertTrue(controller.statusMessage?.contains("Couldn't load") == true)
    }

    func testSingleSelectionCopiesItem() {
        history.items = [makeItem("copy me")]
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        XCTAssertEqual(controller.selectionSummary, "1 selected")
        controller.copySelection()

        XCTAssertEqual(writer.written.first?.previewText, "copy me")
    }

    func testMultiSelectionBlocksCopyButAllowsDelete() {
        history.items = [makeItem("a"), makeItem("b")]
        controller.reloadSynchronously()
        controller.selectItems(at: [0, 1])

        XCTAssertEqual(controller.selectionSummary, "2 selected")
        controller.copySelection()
        XCTAssertTrue(writer.written.isEmpty)

        controller.deleteSelection(confirming: false)
        XCTAssertTrue(history.items.isEmpty)
    }

    func testPinToggleUpdatesSelection() {
        history.items = [makeItem("pin me")]
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        controller.togglePinForSelection()
        XCTAssertEqual(history.items.first?.isPinned, true)

        controller.selectItems(at: [0])
        controller.togglePinForSelection()
        XCTAssertEqual(history.items.first?.isPinned, false)
    }

    func testClearHistoryRemovesEverything() {
        history.items = [makeItem("a"), makeItem("b")]
        controller.reloadSynchronously()

        controller.clearHistory(confirming: false)

        XCTAssertTrue(history.items.isEmpty)
        XCTAssertEqual(controller.displayedItemCount, 0)
    }

    func testTextSearchFiltersItems() {
        history.items = [makeItem("alpha"), makeItem("beta")]
        controller.reloadSynchronously()

        controller.setSearchQuery("bet")
        XCTAssertEqual(controller.displayedItemCount, 1)
        XCTAssertEqual(controller.displayedItemIDs, [history.items[1].id])

        controller.setSearchQuery("zzz")
        XCTAssertEqual(controller.displayedItemCount, 0)
        XCTAssertTrue(controller.statusMessage?.contains("No items match") == true)
    }

    func testDateFilter() {
        let now = Date().timeIntervalSince1970
        history.items = [
            makeItem("recent", capturedAt: now - 60),
            makeItem("old", capturedAt: now - 100_000)
        ]
        controller.reloadSynchronously()

        controller.selectDateFilter(.lastHour)
        XCTAssertEqual(controller.displayedItemCount, 1)
        XCTAssertEqual(controller.displayedItemIDs, [history.items[0].id])

        controller.selectDateFilter(nil)
        XCTAssertEqual(controller.displayedItemCount, 2)
    }

    func testApplicationFilter() {
        history.items = [
            makeItem("a", bundleIdentifier: "com.a", application: "App A"),
            makeItem("b", bundleIdentifier: "com.b", application: "App B")
        ]
        controller.reloadSynchronously()

        XCTAssertTrue(controller.availableApplicationIdentifiers.contains("com.a"))
        controller.selectApplicationFilter("com.a")

        XCTAssertEqual(controller.displayedItemCount, 1)
        XCTAssertEqual(controller.displayedItemIDs, [history.items[0].id])
    }

    func testCategoryNavigationAndManualCorrection() {
        history.items = [
            makeItem("mail", categoryKey: "email"),
            makeItem("plain")
        ]
        controller.reloadSynchronously()

        controller.selectCategory(.email)
        XCTAssertEqual(controller.displayedItemCount, 1)

        controller.selectItems(at: [0])
        XCTAssertEqual(controller.selectedItems().first?.previewText, "mail")

        controller.setCategoryForSelection("code")
        XCTAssertEqual(
            history.items.first(where: { $0.previewText == "mail" })?.categoryKey,
            "code"
        )

        controller.selectCategory(.snippets)
        XCTAssertEqual(controller.displayedItemCount, 1)

        controller.selectItems(at: [0])
        controller.setCategoryForSelection(nil)
        XCTAssertNil(history.items.first(where: { $0.previewText == "mail" })?.categoryKey)

        controller.selectCategory(.all)
        XCTAssertEqual(controller.displayedItemCount, 2)
    }

    func testPasteSelectionUsesPasteService() {
        history.items = [makeItem("paste me")]
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        controller.pasteSelection()

        XCTAssertEqual(pasteService.pasted.count, 1)
        XCTAssertEqual(pasteService.pasted.first?.item.previewText, "paste me")
    }

    func testEditTextForSelection() throws {
        history.items = [makeItem("original")]
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        try controller.editTextForSelection("updated text")

        XCTAssertEqual(history.items.first?.previewText, "updated text")
        XCTAssertEqual(history.items.first?.representations.first?.textValue, "updated text")
    }

    func testQuickActionResultCopyPlainText() throws {
        history.items = [makeItem("plain value")]
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        try controller.copyAsPlainTextForSelection()

        XCTAssertEqual(quickActions.copiedTexts, ["plain value"])
    }

    func testApplyHistorySettings() throws {
        try controller.applyHistorySettings(maximumItems: 50, days: 2)

        XCTAssertEqual(historySettings.settings.maximumItemCount, 50)
        XCTAssertEqual(historySettings.settings.maximumAgeDays, 2)
    }

    func testApplyShortcutsForwardsToService() throws {
        let popupKey = HotKey(keyCode: 11, modifiers: HotKey.command | HotKey.option)
        let managerKey = HotKey(keyCode: 46, modifiers: HotKey.command | HotKey.shift)

        try controller.applyShortcuts(popup: popupKey, manager: managerKey)

        XCTAssertEqual(shortcutConfiguration.updates.count, 2)
        XCTAssertEqual(shortcutConfiguration.updates[0].0, popupKey)
        XCTAssertEqual(shortcutConfiguration.updates[0].1, .showPopup)
        XCTAssertEqual(shortcutConfiguration.updates[1].1, .showManager)
    }

    func testCommandCCopiesSelection() throws {
        history.items = [makeItem("copy me")]
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "c",
            charactersIgnoringModifiers: "c",
            isARepeat: false,
            keyCode: 8
        ))

        XCTAssertTrue(controller.handleKeyEvent(event))
        XCTAssertEqual(writer.written.first?.previewText, "copy me")
    }

    func testCommandPTogglesPin() throws {
        history.items = [makeItem("pin me")]
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "p",
            charactersIgnoringModifiers: "p",
            isARepeat: false,
            keyCode: 35
        ))

        XCTAssertTrue(controller.handleKeyEvent(event))
        XCTAssertEqual(history.items.first?.isPinned, true)
    }

    func testDeleteWithNoSelectionIsNotHandled() throws {
        controller.reloadSynchronously()

        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: String(UnicodeScalar(127)!),
            charactersIgnoringModifiers: String(UnicodeScalar(127)!),
            isARepeat: false,
            keyCode: 51
        ))

        XCTAssertFalse(controller.handleKeyEvent(event))
    }

    func testCompactRowsAreApplied() {
        history.items = [makeItem("one")]
        displaySettings.value.compactRows = true
        controller.reloadSynchronously()

        XCTAssertEqual(controller.listRowHeight, 38)

        displaySettings.value.compactRows = false
        controller.reloadSynchronously()
        XCTAssertEqual(controller.listRowHeight, 46)
    }

    func testViewModeSwitchPreservesItems() {
        history.items = [makeItem("one"), makeItem("two")]
        controller.reloadSynchronously()

        controller.setViewMode(.grid)
        XCTAssertEqual(controller.currentViewMode, .grid)
        XCTAssertEqual(controller.displayedItemCount, 2)

        controller.setViewMode(.list)
        XCTAssertEqual(controller.currentViewMode, .list)
        XCTAssertEqual(controller.displayedItemCount, 2)
    }

    func testCopyFailureReportsStatus() {
        history.items = [makeItem("fail")]
        writer.error = AppError.clipboardFailure(operation: "test")
        controller.reloadSynchronously()
        controller.selectItems(at: [0])

        controller.copySelection()

        XCTAssertTrue(controller.statusMessage?.contains("clipboard operation failed") == true)
    }

    func testDashboardExposesTagAndPasteControls() throws {
        history.items = [makeItem("one")]
        controller.reloadSynchronously()

        let window = try XCTUnwrap(controller.window)
        let contentView = try XCTUnwrap(window.contentView)

        XCTAssertNotNil(findView(in: contentView, identifier: "manager.tags"))
        XCTAssertNotNil(findView(in: contentView, identifier: "manager.paste"))
        XCTAssertNotNil(findView(in: contentView, identifier: "manager.footer"))
        XCTAssertNotNil(findView(in: contentView, identifier: "manager.previewCopy"))

        let paste = findView(in: contentView, identifier: "manager.paste") as? NSButton
        XCTAssertFalse(paste?.isEnabled ?? true, "Paste is disabled without a selection")

        controller.selectItems(at: [0])
        XCTAssertTrue(paste?.isEnabled ?? false, "Paste is enabled for a single selection")
    }

    private func findView(in view: NSView, identifier: String) -> NSView? {
        if view.accessibilityIdentifier() == identifier {
            return view
        }
        for subview in view.subviews {
            if let found = findView(in: subview, identifier: identifier) {
                return found
            }
        }
        return nil
    }
}
