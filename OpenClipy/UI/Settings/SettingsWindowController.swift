import AppKit

final class SettingsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private let settings: SettingsConfiguring
    private let shortcuts: ShortcutConfiguring?
    private let historyClearer: HistoryClearing?
    private let logger: Logging?
    private let permission: PastePermissionChecking

    private var monitoringCheckbox: NSButton?
    private var itemsField: NSTextField?
    private var daysField: NSTextField?
    private var popupLimitField: NSTextField?
    private var closeAfterSelectionCheckbox: NSButton?
    private var compactRowsCheckbox: NSButton?
    private var sensitiveFilteringCheckbox: NSButton?
    private var screenshotCheckbox: NSButton?
    private var contentTypeCheckboxes: [ClipboardContentType: NSButton] = [:]
    private var bundleTable: NSTableView?
    private var bundleEmptyLabel: NSTextField?
    private var bundleField: NSTextField?
    private var bundleIdentifiers: [String] = []
    private var popupRecorder: ShortcutRecorderButton?
    private var managerRecorder: ShortcutRecorderButton?
    private var statusLabel: NSTextField?
    private var permissionStatusLabel: NSTextField?
    private var paneContainer: NSView?
    private var sectionControl: NSSegmentedControl?
    private var paneViews: [NSView] = []
    private var activationObserver: NSObjectProtocol?

    private static let paneTitles = [
        "General",
        "Appearance",
        "History",
        "Shortcuts",
        "Privacy",
        "Advanced"
    ]

    init(
        settings: SettingsConfiguring,
        shortcuts: ShortcutConfiguring? = nil,
        historyClearer: HistoryClearing? = nil,
        logger: Logging? = nil,
        permission: PastePermissionChecking = SystemPastePermission()
    ) {
        self.settings = settings
        self.shortcuts = shortcuts
        self.historyClearer = historyClearer
        self.logger = logger
        self.permission = permission

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "OpenClipy Settings"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 640, height: 560)
        window.setFrameAutosaveName("OpenClipySettingsWindow")
        window.center()

        super.init(window: window)
        window.contentView = makeContentView()
        refreshFromSettings()

        // Returning from System Settings re-activates the app; re-read the real
        // trust state instead of trusting a cached value or the previous label.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, self.window?.isVisible == true else {
                return
            }
            self.updatePermissionStatus()
        }
    }

    deinit {
        if let activationObserver = activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("SettingsWindowController does not support NSCoder")
    }

    override func showWindow(_ sender: Any?) {
        refreshFromSettings()
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    var statusText: String? {
        guard let statusLabel = statusLabel, !statusLabel.isHidden else {
            return nil
        }
        return statusLabel.stringValue
    }

    // MARK: - Actions

    @objc private func applyTapped() {
        do {
            let updated = try buildSettingsFromControls()
            try apply(
                settings: updated,
                popupHotKey: popupRecorder?.hotKey,
                managerHotKey: managerRecorder?.hotKey
            )
        } catch {
            showStatus(errorText(error), isError: true)
        }
    }

    func apply(settings updated: AppSettings, popupHotKey: HotKey?, managerHotKey: HotKey?) throws {
        try settings.update(updated)

        if let shortcuts = shortcuts {
            if let popupHotKey = popupHotKey {
                try shortcuts.updateShortcut(popupHotKey, for: .showPopup)
            }
            if let managerHotKey = managerHotKey {
                try shortcuts.updateShortcut(managerHotKey, for: .showManager)
            }
        }

        refreshFromSettings()
        showStatus("Saved", isError: false)
        logger?.log(LogEvent(category: "settings", name: "settings_saved"))
    }

    @objc private func clearHistoryTapped() {
        clearHistory(confirming: true)
    }

    func clearHistory(confirming: Bool) {
        guard let historyClearer = historyClearer else {
            showStatus("History clearing is unavailable.", isError: true)
            return
        }

        let perform = { [weak self] in
            guard let self = self else {
                return
            }
            do {
                try historyClearer.clearAll()
                self.showStatus("History cleared", isError: false)
            } catch {
                self.showStatus(self.errorText(error), isError: true)
            }
        }

        if confirming, let window = window {
            let alert = NSAlert()
            alert.messageText = "Clear all clipboard history?"
            alert.informativeText = "Every entry and stored attachment will be deleted, including pinned items."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Clear History")
            alert.addButton(withTitle: "Cancel")
            if #available(macOS 11.0, *) {
                alert.buttons.first?.hasDestructiveAction = true
            }
            alert.beginSheetModal(for: window) { response in
                if response == .alertFirstButtonReturn {
                    perform()
                }
            }
        } else {
            perform()
        }
    }

    @objc private func addBundleIdentifierTapped() {
        guard let value = bundleField?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return
        }

        if !bundleIdentifiers.contains(value) {
            bundleIdentifiers.append(value)
            bundleIdentifiers.sort()
            bundleTable?.reloadData()
            updateBundleEmptyState()
        }
        bundleField?.stringValue = ""
    }

    @objc private func removeBundleIdentifierTapped() {
        guard let table = bundleTable, table.selectedRow >= 0, table.selectedRow < bundleIdentifiers.count else {
            return
        }
        bundleIdentifiers.remove(at: table.selectedRow)
        table.reloadData()
        updateBundleEmptyState()
    }

    @objc private func sectionChanged() {
        showPane(at: sectionControl?.selectedSegment ?? 0)
    }

    @objc private func openAccessibilitySettingsTapped() {
        permission.openSystemSettings()
        updatePermissionStatus()
    }

    @objc private func requestAccessibilityTapped() {
        permission.requestPermission()
        updatePermissionStatus()
        showStatus("Waiting for macOS to confirm Accessibility access…", isError: false)
    }

    @objc private func recheckAccessibilityTapped() {
        updatePermissionStatus()
        showStatus(
            permission.isTrusted
                ? "macOS confirms Accessibility access is granted."
                : "macOS reports Accessibility access is not granted yet.",
            isError: !permission.isTrusted
        )
    }

    @objc private func revealDataFolderTapped() {
        guard let url = dataDirectoryURL else {
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - Data

    private func buildSettingsFromControls() throws -> AppSettings {
        var updated = settings.current()

        updated.monitoringEnabled = monitoringCheckbox?.state == .on
        updated.popupClosesAfterSelection = closeAfterSelectionCheckbox?.state == .on
        updated.compactRows = compactRowsCheckbox?.state == .on
        updated.sensitiveContentFilteringEnabled = sensitiveFilteringCheckbox?.state == .on
        updated.captureScreenshots = screenshotCheckbox?.state == .on

        guard let items = Int(itemsField?.stringValue ?? ""), items > 0 else {
            throw SettingsError.invalidHistoryItems
        }
        guard let days = Int(daysField?.stringValue ?? ""), days > 0 else {
            throw SettingsError.invalidRetentionDays
        }
        guard let popupLimit = Int(popupLimitField?.stringValue ?? ""), popupLimit > 0 else {
            throw SettingsError.invalidPopupItemLimit
        }

        updated.maximumHistoryItems = items
        updated.retentionDays = days
        updated.popupItemLimit = popupLimit

        updated.excludedBundleIdentifiers = Set(
            bundleIdentifiers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )

        updated.excludedContentTypes = Set(
            contentTypeCheckboxes.compactMap { type, checkbox in
                checkbox.state == .on ? type : nil
            }
        )

        return updated
    }

    private func refreshFromSettings() {
        let current = settings.current()

        monitoringCheckbox?.state = current.monitoringEnabled ? .on : .off
        itemsField?.stringValue = "\(current.maximumHistoryItems)"
        daysField?.stringValue = "\(current.retentionDays)"
        popupLimitField?.stringValue = "\(current.popupItemLimit)"
        closeAfterSelectionCheckbox?.state = current.popupClosesAfterSelection ? .on : .off
        compactRowsCheckbox?.state = current.compactRows ? .on : .off
        sensitiveFilteringCheckbox?.state = current.sensitiveContentFilteringEnabled ? .on : .off
        screenshotCheckbox?.state = current.captureScreenshots ? .on : .off

        for (type, checkbox) in contentTypeCheckboxes {
            checkbox.state = current.excludedContentTypes.contains(type) ? .on : .off
        }

        bundleIdentifiers = current.excludedBundleIdentifiers.sorted()
        bundleTable?.reloadData()
        updateBundleEmptyState()
        updatePermissionStatus()

        if let shortcuts = shortcuts {
            popupRecorder?.updateHotKey(shortcuts.currentHotKey(for: .showPopup))
            managerRecorder?.updateHotKey(shortcuts.currentHotKey(for: .showManager))
        }
    }

    private func updateBundleEmptyState() {
        bundleEmptyLabel?.isHidden = !bundleIdentifiers.isEmpty
    }

    private func updatePermissionStatus() {
        let trusted = permission.isTrusted
        permissionStatusLabel?.stringValue = trusted
            ? "macOS confirms Accessibility access is granted. Paste will work in other apps."
            : "macOS reports Accessibility access is not granted. Pasting into other apps is blocked until it is enabled for this exact app copy."
        permissionStatusLabel?.textColor = trusted ? AppColors.accent : AppColors.destructive
    }

    private func showStatus(_ message: String, isError: Bool) {
        statusLabel?.stringValue = message
        statusLabel?.textColor = isError ? AppColors.destructive : AppColors.secondaryLabel
        statusLabel?.isHidden = false
        AccessibilitySupport.announceChange(of: statusLabel)
    }

    private func errorText(_ error: Error) -> String {
        if let error = error as? SettingsError {
            return error.errorDescription ?? "Invalid settings."
        }
        if let error = error as? AppError {
            return error.errorDescription ?? "Could not save settings."
        }
        if let error = error as? HotKeyError {
            switch error {
            case .invalidCombination:
                return "Shortcuts need at least one modifier key."
            case .registrationConflict:
                return "That shortcut is already in use."
            }
        }
        return "Could not save settings."
    }

    private var dataDirectoryURL: URL? {
        guard let identifier = Bundle.main.bundleIdentifier else {
            return nil
        }
        return try? ApplicationStorageLocation.applicationSupport(
            applicationIdentifier: identifier
        ).baseDirectory
    }

    // MARK: - Bundle identifier table

    func numberOfRows(in tableView: NSTableView) -> Int {
        bundleIdentifiers.count
    }

    func tableView(
        _ tableView: NSTableView,
        viewFor tableColumn: NSTableColumn?,
        row: Int
    ) -> NSView? {
        guard row < bundleIdentifiers.count else {
            return nil
        }

        let identifier = NSUserInterfaceItemIdentifier("BundleCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView
            ?? makeBundleCell(identifier: identifier)
        cell.textField?.stringValue = bundleIdentifiers[row]
        cell.setAccessibilityLabel(bundleIdentifiers[row])
        return cell
    }

    private func makeBundleCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier
        let label = NSTextField(labelWithString: "")
        label.font = AppTypography.body
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: AppSpacing.tight),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -AppSpacing.tight),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    // MARK: - UI construction

    private func makeContentView() -> NSView {
        let root = NSView()

        let sectionControl = NSSegmentedControl(
            labels: Self.paneTitles,
            trackingMode: .selectOne,
            target: self,
            action: #selector(sectionChanged)
        )
        sectionControl.selectedSegment = 0
        sectionControl.segmentStyle = .rounded
        sectionControl.setAccessibilityLabel("Settings sections")
        sectionControl.setAccessibilityIdentifier("settings.tabs")
        sectionControl.translatesAutoresizingMaskIntoConstraints = false
        self.sectionControl = sectionControl

        let paneContainer = NSView()
        paneContainer.translatesAutoresizingMaskIntoConstraints = false
        self.paneContainer = paneContainer

        let general = makeGeneralPane()
        let appearance = makeAppearancePane()
        let history = makeHistoryPane()
        let shortcuts = makeShortcutsPane()
        let privacy = makePrivacyPane()
        let advanced = makeAdvancedPane()
        paneViews = [general, appearance, history, shortcuts, privacy, advanced]

        for (index, pane) in paneViews.enumerated() {
            pane.translatesAutoresizingMaskIntoConstraints = false
            paneContainer.addSubview(pane)
            NSLayoutConstraint.activate([
                pane.topAnchor.constraint(equalTo: paneContainer.topAnchor),
                pane.leadingAnchor.constraint(equalTo: paneContainer.leadingAnchor),
                pane.trailingAnchor.constraint(equalTo: paneContainer.trailingAnchor),
                pane.bottomAnchor.constraint(equalTo: paneContainer.bottomAnchor)
            ])
            pane.isHidden = index != 0
        }

        let statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = AppTypography.subheadline
        statusLabel.textColor = AppColors.secondaryLabel
        statusLabel.isHidden = true
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setAccessibilityLabel("Settings status")
        statusLabel.setAccessibilityIdentifier("settings.status")
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        self.statusLabel = statusLabel

        let applyButton = NSButton(title: "Apply", target: self, action: #selector(applyTapped))
        applyButton.bezelStyle = .rounded
        applyButton.keyEquivalent = "\r"
        applyButton.setAccessibilityLabel("Apply settings")
        applyButton.setAccessibilityIdentifier("settings.apply")
        applyButton.translatesAutoresizingMaskIntoConstraints = false

        let separator = NativeViewFactory.separator()
        separator.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(sectionControl)
        root.addSubview(paneContainer)
        root.addSubview(separator)
        root.addSubview(statusLabel)
        root.addSubview(applyButton)

        NSLayoutConstraint.activate([
            sectionControl.topAnchor.constraint(equalTo: root.topAnchor, constant: AppSpacing.large),
            sectionControl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: AppSpacing.extraLarge),
            sectionControl.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -AppSpacing.extraLarge),

            paneContainer.topAnchor.constraint(equalTo: sectionControl.bottomAnchor, constant: AppSpacing.medium),
            paneContainer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            paneContainer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            paneContainer.bottomAnchor.constraint(equalTo: separator.topAnchor, constant: -AppSpacing.small),

            separator.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            separator.heightAnchor.constraint(equalToConstant: AppSpacing.hairline),

            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: AppSpacing.extraLarge),
            statusLabel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -AppSpacing.large),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: applyButton.leadingAnchor, constant: -AppSpacing.medium),

            applyButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -AppSpacing.extraLarge),
            applyButton.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            applyButton.widthAnchor.constraint(equalToConstant: 84),

            statusLabel.topAnchor.constraint(greaterThanOrEqualTo: separator.bottomAnchor, constant: AppSpacing.small)
        ])

        return root
    }

    private func showPane(at index: Int) {
        guard index >= 0, index < paneViews.count else {
            return
        }
        for (paneIndex, pane) in paneViews.enumerated() {
            pane.isHidden = paneIndex != index
        }
    }

    private func makeGeneralPane() -> NSView {
        let checkbox = NSButton(
            checkboxWithTitle: "Monitor clipboard changes",
            target: nil,
            action: nil
        )
        checkbox.state = .on
        checkbox.setAccessibilityIdentifier("settings.monitoring")
        monitoringCheckbox = checkbox

        let note = noteLabel(
            "Turning this off pauses new captures. Existing history is kept, and "
            + "pinned items remain available. Monitoring can also be paused from the menu bar."
        )

        let limit = numberField(
            identifier: "settings.popupItemLimit",
            label: "Items shown in the popup",
            range: 1...500
        )
        popupLimitField = limit

        let closeCheckbox = NSButton(
            checkboxWithTitle: "Close the popup after copying",
            target: nil,
            action: nil
        )
        closeCheckbox.setAccessibilityIdentifier("settings.popupClose")
        closeAfterSelectionCheckbox = closeCheckbox

        let version = noteLabel("OpenClipy \(AppInfo.mainBundle().versionDescription)")

        return makePane(
            title: "General",
            identifier: "settings.generalPane",
            content: [
                NativeViewFactory.sectionHeader("Clipboard Monitoring"),
                checkbox,
                note,
                NativeViewFactory.sectionHeader("Popup"),
                labeledRow(title: "Items shown", field: limit),
                closeCheckbox,
                NativeViewFactory.sectionHeader("About"),
                version
            ]
        )
    }

    private func makeAppearancePane() -> NSView {
        let compactCheckbox = NSButton(
            checkboxWithTitle: "Use compact rows",
            target: nil,
            action: nil
        )
        compactCheckbox.setAccessibilityIdentifier("settings.compactRows")
        compactRowsCheckbox = compactCheckbox

        let note = noteLabel(
            "OpenClipy follows the system Light or Dark appearance automatically. "
            + "Reduce Motion is respected for window animations."
        )

        return makePane(
            title: "Appearance",
            identifier: "settings.appearancePane",
            content: [
                NativeViewFactory.sectionHeader("List Density"),
                compactCheckbox,
                note,
                NativeViewFactory.sectionHeader("System Appearance"),
                noteLabel("Colors and typography come from the active macOS appearance.")
            ]
        )
    }

    private func makeHistoryPane() -> NSView {
        let items = numberField(
            identifier: "settings.historyItems",
            label: "Maximum history items",
            range: 1...10_000
        )
        let days = numberField(
            identifier: "settings.retentionDays",
            label: "Retention days",
            range: 1...365
        )
        itemsField = items
        daysField = days

        let clearButton = NSButton(
            title: "Clear History…",
            target: self,
            action: #selector(clearHistoryTapped)
        )
        clearButton.bezelStyle = .rounded
        clearButton.controlSize = .small
        clearButton.setAccessibilityIdentifier("settings.clearHistory")

        let note = noteLabel("Limits apply to unpinned items. Pinned items are always kept.")

        let screenshotCheckbox = NSButton(
            checkboxWithTitle: "Add new screenshots from the macOS screenshot folder",
            target: nil,
            action: nil
        )
        screenshotCheckbox.setAccessibilityIdentifier("settings.captureScreenshots")
        self.screenshotCheckbox = screenshotCheckbox
        let screenshotNote = noteLabel(
            "Screenshots are read locally and never uploaded. Only new files created "
            + "while clipboard monitoring is enabled are added."
        )

        return makePane(
            title: "Clipboard History",
            identifier: "settings.historyPane",
            content: [
                NativeViewFactory.sectionHeader("History Limits"),
                labeledRow(title: "Maximum items", field: items),
                labeledRow(title: "Retention days", field: days),
                note,
                NativeViewFactory.sectionHeader("Screenshots"),
                screenshotCheckbox,
                screenshotNote,
                clearButton
            ]
        )
    }

    private func makeShortcutsPane() -> NSView {
        let popup = ShortcutRecorderButton(
            hotKey: shortcuts?.currentHotKey(for: .showPopup) ?? ShortcutAction.showPopup.defaultHotKey
        )
        let manager = ShortcutRecorderButton(
            hotKey: shortcuts?.currentHotKey(for: .showManager) ?? ShortcutAction.showManager.defaultHotKey
        )
        popup.setAccessibilityIdentifier("settings.popupShortcut")
        manager.setAccessibilityIdentifier("settings.managerShortcut")
        popupRecorder = popup
        managerRecorder = manager

        let note = noteLabel(
            "Click a shortcut, then press a new combination. Escape cancels. "
            + "Changes apply when you click Apply."
        )

        return makePane(
            title: "Keyboard Shortcuts",
            identifier: "settings.shortcutsPane",
            content: [
                NativeViewFactory.sectionHeader("Global Shortcuts"),
                labeledRow(title: "Show popup", view: popup),
                labeledRow(title: "Show manager", view: manager),
                note
            ]
        )
    }

    private func makePrivacyPane() -> NSView {
        let sensitiveCheckbox = NSButton(
            checkboxWithTitle: "Filter likely secrets (best effort)",
            target: nil,
            action: nil
        )
        sensitiveCheckbox.setAccessibilityIdentifier("settings.sensitiveFiltering")
        sensitiveFilteringCheckbox = sensitiveCheckbox

        let privacyNote = noteLabel(
            "Concealed and transient pasteboard types are always ignored. Secret "
            + "filtering is heuristic and can miss sensitive content or hide legitimate clips."
        )

        let permissionLabel = noteLabel("Accessibility permission not granted.")
        permissionStatusLabel = permissionLabel

        let permissionButton = NSButton(
            title: "Open System Settings",
            target: self,
            action: #selector(openAccessibilitySettingsTapped)
        )
        permissionButton.bezelStyle = .rounded
        permissionButton.controlSize = .small
        permissionButton.setAccessibilityLabel("Open Accessibility settings")

        let requestButton = NSButton(
            title: "Request Access",
            target: self,
            action: #selector(requestAccessibilityTapped)
        )
        requestButton.bezelStyle = .rounded
        requestButton.controlSize = .small
        requestButton.setAccessibilityLabel("Request Accessibility access")

        let recheckButton = NSButton(
            title: "Re-check",
            target: self,
            action: #selector(recheckAccessibilityTapped)
        )
        recheckButton.bezelStyle = .rounded
        recheckButton.controlSize = .small
        recheckButton.setAccessibilityLabel("Re-check Accessibility status")

        let permissionButtons = NSStackView(views: [requestButton, permissionButton, recheckButton])
        permissionButtons.orientation = .horizontal
        permissionButtons.spacing = AppSpacing.small
        permissionButtons.alignment = .centerY

        let typeStack = NSStackView()
        typeStack.orientation = .vertical
        typeStack.alignment = .leading
        typeStack.spacing = AppSpacing.tight

        for type in ClipboardContentType.allCases {
            let checkbox = NSButton(
                checkboxWithTitle: type.displayName,
                target: nil,
                action: nil
            )
            checkbox.setAccessibilityIdentifier("settings.exclude.\(type.rawValue)")
            contentTypeCheckboxes[type] = checkbox
            typeStack.addArrangedSubview(checkbox)
        }

        let tableContainer = makeBundleTableContainer()

        let field = NSTextField()
        field.placeholderString = "com.example.app"
        field.setAccessibilityLabel("Bundle identifier")
        field.setAccessibilityIdentifier("settings.bundleField")
        bundleField = field

        let addButton = NSButton(
            title: "Add",
            target: self,
            action: #selector(addBundleIdentifierTapped)
        )
        addButton.bezelStyle = .rounded
        addButton.controlSize = .small
        addButton.setAccessibilityLabel("Add excluded application")
        addButton.setAccessibilityIdentifier("settings.addBundle")

        let removeButton = NSButton(
            title: "Remove",
            target: self,
            action: #selector(removeBundleIdentifierTapped)
        )
        removeButton.bezelStyle = .rounded
        removeButton.controlSize = .small
        removeButton.setAccessibilityLabel("Remove excluded application")
        removeButton.setAccessibilityIdentifier("settings.removeBundle")

        let addRow = NSStackView(views: [field, addButton, removeButton])
        addRow.orientation = .horizontal
        addRow.spacing = AppSpacing.small
        addRow.alignment = .centerY
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true

        let note = noteLabel(
            "Excluded applications and content types are not captured. Existing history is unchanged."
        )

        return makePane(
            title: "Privacy & Security",
            identifier: "settings.privacyPane",
            content: [
                NativeViewFactory.sectionHeader("Sensitive Content"),
                sensitiveCheckbox,
                privacyNote,
                NativeViewFactory.sectionHeader("Accessibility"),
                permissionLabel,
                permissionButtons,
                NativeViewFactory.sectionHeader("Excluded Content Types"),
                typeStack,
                NativeViewFactory.sectionHeader("Excluded Applications"),
                tableContainer,
                addRow,
                note
            ]
        )
    }

    private func makeAdvancedPane() -> NSView {
        let info = AppInfo.mainBundle()
        let path = dataDirectoryURL?.path ?? "Unavailable"

        let revealButton = NSButton(
            title: "Reveal in Finder",
            target: self,
            action: #selector(revealDataFolderTapped)
        )
        revealButton.bezelStyle = .rounded
        revealButton.controlSize = .small
        revealButton.setAccessibilityLabel("Reveal data folder in Finder")
        revealButton.setAccessibilityIdentifier("settings.revealData")
        revealButton.isEnabled = dataDirectoryURL != nil

        return makePane(
            title: "Advanced",
            identifier: "settings.advancedPane",
            content: [
                NativeViewFactory.sectionHeader("Version"),
                noteLabel("\(info.name) \(info.versionDescription)"),
                NativeViewFactory.sectionHeader("Storage"),
                noteLabel(path),
                revealButton,
                NativeViewFactory.sectionHeader("Diagnostics"),
                noteLabel("Clipboard history is stored locally on this Mac. No clipboard content is transmitted.")
            ]
        )
    }

    private func makeBundleTableContainer() -> NSView {
        let table = NSTableView()
        table.headerView = nil
        table.rowHeight = 22
        table.delegate = self
        table.dataSource = self
        table.setAccessibilityLabel("Excluded applications")
        table.setAccessibilityIdentifier("settings.exclusions")
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("bundle")))
        bundleTable = table

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.heightAnchor.constraint(equalToConstant: 110).isActive = true
        container.addSubview(scroll)

        let emptyLabel = NSTextField(labelWithString: "No excluded applications")
        emptyLabel.font = AppTypography.subheadline
        emptyLabel.textColor = AppColors.tertiaryLabel
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(emptyLabel)
        bundleEmptyLabel = emptyLabel

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: AppSpacing.small),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -AppSpacing.small)
        ])

        return container
    }

    private func makePane(title: String, identifier: String, content: [NSView]) -> NSView {
        let container = NSView()
        container.setAccessibilityIdentifier(identifier)

        let stack = NSStackView(views: [
            NativeViewFactory.sectionHeader(title)
        ] + content)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = AppSpacing.medium
        stack.translatesAutoresizingMaskIntoConstraints = false

        let document = FlippedDocumentView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        container.addSubview(scroll)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),

            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: AppSpacing.extraLarge),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: AppSpacing.extraLarge),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -AppSpacing.extraLarge),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -AppSpacing.large)
        ])
        return container
    }

    private func noteLabel(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = AppTypography.subheadline
        label.textColor = AppColors.secondaryLabel
        return label
    }

    private func numberField(
        identifier: String,
        label: String,
        range: ClosedRange<Int>
    ) -> NSTextField {
        let field = NSTextField()
        field.alignment = .right
        field.setAccessibilityLabel(label)
        field.setAccessibilityIdentifier(identifier)
        field.widthAnchor.constraint(equalToConstant: 88).isActive = true

        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        formatter.minimum = NSNumber(value: range.lowerBound)
        formatter.maximum = NSNumber(value: range.upperBound)
        formatter.allowsFloats = false
        field.formatter = formatter
        return field
    }

    private func labeledRow(title: String, field: NSTextField) -> NSView {
        labeledRow(title: title, view: field)
    }

    private func labeledRow(title: String, view: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = AppTypography.body
        label.textColor = AppColors.label
        label.lineBreakMode = .byTruncatingTail
        label.widthAnchor.constraint(equalToConstant: 160).isActive = true

        let row = NSStackView(views: [label, view])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = AppSpacing.small
        return row
    }
}

private final class FlippedDocumentView: NSView {
    override var isFlipped: Bool {
        true
    }
}
