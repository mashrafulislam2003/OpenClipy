import AppKit
import XCTest
@testable import OpenClipy

private final class AccessibilityHistory: ManagerHistoryProviding, PopupHistoryProviding {
    var items: [ClipboardItem] = []

    func allItems() throws -> [ClipboardItem] { items }
    func recentItems(limit: Int) throws -> [ClipboardItem] { Array(items.prefix(limit)) }
    func setPinned(_ isPinned: Bool, for id: UUID) throws {}
    func remove(id: UUID) throws {}
    func remove(ids: [UUID]) throws {}
    func clearAll() throws {}
    func setCategory(_ categoryKey: String?, for ids: [UUID]) throws {}
    func editText(_ text: String, for id: UUID) throws -> ClipboardItem {
        throw AppError.featureUnavailable(feature: "text_editing")
    }
    func setNotes(_ notes: String?, for id: UUID) throws {}
    func setShortcut(_ shortcut: HotKey?, for id: UUID) throws {}
}

private final class AccessibilityWriter: ClipboardItemWriting {
    func write(_ item: ClipboardItem) throws {}
}

private final class AccessibilitySettings: SettingsReading, SettingsConfiguring {
    var value = AppSettings.default
    func current() -> AppSettings { value }
    func update(_ settings: AppSettings) throws { value = settings }
}

final class AccessibilitySmokeTests: XCTestCase {
    private var directory: URL!
    private var attachments: FileSystemAttachmentStore!
    private var history: AccessibilityHistory!
    private var item: ClipboardItem!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenClipyAccessibility-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        attachments = FileSystemAttachmentStore(
            location: ApplicationStorageLocation(baseDirectory: directory)
        )
        history = AccessibilityHistory()
        item = ClipboardItem(
            primaryType: .text,
            previewText: "accessible item",
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.textType,
                    storageKind: .inline,
                    textValue: "accessible item",
                    byteCount: 15
                )
            ]
        )
        history.items = [item]
    }

    override func tearDownWithError() throws {
        if let directory = directory {
            try? FileManager.default.removeItem(at: directory)
        }
        directory = nil
        attachments = nil
        history = nil
        item = nil
        try super.tearDownWithError()
    }

    private func find(_ identifier: String, in view: NSView?) -> NSView? {
        guard let view = view else {
            return nil
        }
        if view.accessibilityIdentifier() == identifier {
            return view
        }
        for subview in view.subviews {
            if let found = find(identifier, in: subview) {
                return found
            }
        }
        return nil
    }

    func testPopupExposesAccessibilityIdentifiers() {
        let popup = QuickPopupController(
            history: history,
            writer: AccessibilityWriter(),
            attachments: attachments,
            logger: RecordingLogger(),
            loadQueue: .main
        )
        popup.show()
        popup.reloadSynchronously()

        let root = popup.windowForTesting?.contentView
        XCTAssertNotNil(find("popup.search", in: root))
        XCTAssertNotNil(find("popup.list", in: root))
        XCTAssertNotNil(find("popup.preview", in: root))
        XCTAssertNotNil(find("popup.status", in: root))
        XCTAssertNotNil(find("popup.hint", in: root))
        XCTAssertNotNil(find("popup.count", in: root))
        XCTAssertNotNil(find("popup.clearHistory", in: root))

        let rail = find("popup.list", in: root) as? NSCollectionView
        XCTAssertEqual(rail?.accessibilityLabel(), "Clipboard history")

        popup.hide()
    }

    func testManagerExposesAccessibilityIdentifiers() {
        let manager = ManagerWindowController(
            history: history,
            writer: AccessibilityWriter(),
            attachments: attachments,
            logger: RecordingLogger(),
            loadQueue: .main
        )
        manager.reloadSynchronously()

        let root = manager.window?.contentView
        for identifier in [
            "manager.search", "manager.list", "manager.sidebar", "manager.preview",
            "manager.status", "manager.copy", "manager.pin", "manager.delete",
            "manager.clear", "manager.organize", "manager.viewMode",
            "manager.dateFilter", "manager.appFilter", "manager.tags",
            "manager.detailTags", "manager.paste", "manager.footer", "manager.previewCopy"
        ] {
            XCTAssertNotNil(find(identifier, in: root), "Missing \(identifier)")
        }

        let sidebar = find("manager.sidebar", in: root) as? NSTableView
        XCTAssertEqual(sidebar?.accessibilityLabel(), "Library")
        manager.close()
    }

    func testManagerUsesNativeSplitViewAndToolbar() {
        let manager = ManagerWindowController(
            history: history,
            writer: AccessibilityWriter(),
            attachments: attachments,
            logger: RecordingLogger(),
            loadQueue: .main
        )

        let split = manager.window?.contentViewController as? NSSplitViewController
        XCTAssertNotNil(split)
        XCTAssertEqual(split?.splitViewItems.count, 3)
        XCTAssertNotNil(manager.window?.toolbar)

        manager.close()
    }

    func testSettingsExposesAllPanes() {
        let controller = SettingsWindowController(settings: AccessibilitySettings())
        let root = controller.window?.contentView

        for identifier in [
            "settings.generalPane",
            "settings.appearancePane",
            "settings.historyPane",
            "settings.shortcutsPane",
            "settings.privacyPane",
            "settings.advancedPane"
        ] {
            XCTAssertNotNil(find(identifier, in: root), "Missing \(identifier)")
        }

        let sectionControl = find("settings.tabs", in: root) as? NSSegmentedControl
        XCTAssertEqual(sectionControl?.segmentCount, 6)

        controller.close()
    }

    func testSettingsExposesAccessibilityIdentifiers() {
        let settings = AccessibilitySettings()
        let controller = SettingsWindowController(settings: settings)

        let root = controller.window?.contentView
        XCTAssertNotNil(find("settings.tabs", in: root))
        XCTAssertNotNil(find("settings.apply", in: root))
        XCTAssertNotNil(find("settings.status", in: root))
        XCTAssertNotNil(find("settings.monitoring", in: root))
        XCTAssertNotNil(find("settings.sensitiveFiltering", in: root))

        controller.close()
    }

    func testManagerShortcutKeysAreHandled() throws {
        let manager = ManagerWindowController(
            history: history,
            writer: AccessibilityWriter(),
            attachments: attachments,
            logger: RecordingLogger(),
            loadQueue: .main
        )
        manager.reloadSynchronously()
        manager.selectItems(at: [0])

        let copyEvent = try XCTUnwrap(NSEvent.keyEvent(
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
        XCTAssertTrue(manager.handleKeyEvent(copyEvent))
        manager.close()
    }
}
