import AppKit

final class SettingsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private let settings: SettingsConfiguring
    private let shortcuts: ShortcutConfiguring?
    private let historyClearer: HistoryClearing?
    private let logger: Logging?

    private var monitoringCheckbox: NSButton?
    private var itemsField: NSTextField?
    private var daysField: NSTextField?
    private var popupLimitField: NSTextField?
    private var closeAfterSelectionCheckbox: NSButton?
    private var compactRowsCheckbox: NSButton?
    private var sensitiveFilteringCheckbox: NSButton?
    private var contentTypeCheckboxes: [ClipboardContentType: NSButton] = [:]
    private var bundleTable: NSTableView?
    private var bundleEmptyLabel: NSTextField?
    private var bundleField: NSTextField?
    private var bundleIdentifiers: [String] = []
    private var popupRecorder: ShortcutRecorderButton?
    private var managerRecorder: ShortcutRecorderButton?
    private var statusLabel: NSTextField?

    init(
        settings: SettingsConfiguring,
        shortcuts: ShortcutConfiguring? = nil,
        historyClearer: HistoryClearing? = nil,
        logger: Logging? = nil
    ) {
        self.settings = settings
        self.shortcuts = shortcuts
        self.historyClearer = historyClearer
        self.logger = logger

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 560),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "OpenClipy Settings"
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        window.contentView = makeContentView()
        refreshFromSettings()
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
    }

    // MARK: - Data

    private func buildSettingsFromControls() throws -> AppSettings {
        var updated = settings.current()

        updated.monitoringEnabled = monitoringCheckbox?.state == .on
        updated.popupClosesAfterSelection = closeAfterSelectionCheckbox?.state == .on
        updated.compactRows = compactRowsCheckbox?.state == .on
        updated.sensitiveContentFilteringEnabled = sensitiveFilteringCheckbox?.state == .on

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

        for (type, checkbox) in contentTypeCheckboxes {
            checkbox.state = current.excludedContentTypes.contains(type) ? .on : .off
        }

        bundleIdentifiers = current.excludedBundleIdentifiers.sorted()
        bundleTable?.reloadData()
        updateBundleEmptyState()

        if let shortcuts = shortcuts {
            popupRecorder?.updateHotKey(shortcuts.currentHotKey(for: .showPopup))
            managerRecorder?.updateHotKey(shortcuts.currentHotKey(for: .showManager))
        }
    }

    private func updateBundleEmptyState() {
        bundleEmptyLabel?.isHidden = !bundleIdentifiers.isEmpty
    }

    private func showStatus(_ message: String, isError: Bool) {
        statusLabel?.stringValue = message
        statusLabel?.textColor = isError ? .systemRed : .secondaryLabelColor
        statusLabel?.isHidden = false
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
        return cell
    }

    private func makeBundleCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier
        let label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: 12)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    // MARK: - UI construction

    private func makeContentView() -> NSView {
        let root = NSView()

        let tabView = NSTabView()
        tabView.setAccessibilityLabel("Settings sections")
        tabView.setAccessibilityIdentifier("settings.tabs")
        tabView.translatesAutoresizingMaskIntoConstraints = false
        tabView.addTabViewItem(makeTab(title: "General", view: makeGeneralTab()))
        tabView.addTabViewItem(makeTab(title: "History", view: makeHistoryTab()))
        tabView.addTabViewItem(makeTab(title: "Exclusions", view: makeExclusionsTab()))
        tabView.addTabViewItem(makeTab(title: "Popup", view: makePopupTab()))
        tabView.addTabViewItem(makeTab(title: "Shortcuts", view: makeShortcutsTab()))

        let statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.isHidden = true
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setAccessibilityLabel("Settings status")
        statusLabel.setAccessibilityIdentifier("settings.status")
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        let applyButton = NSButton(title: "Apply", target: self, action: #selector(applyTapped))
        applyButton.bezelStyle = .rounded
        applyButton.keyEquivalent = "\r"
        applyButton.setAccessibilityIdentifier("settings.apply")
        applyButton.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(tabView)
        root.addSubview(statusLabel)
        root.addSubview(applyButton)

        NSLayoutConstraint.activate([
            tabView.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            tabView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            tabView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            tabView.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -8),

            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            statusLabel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: applyButton.leadingAnchor, constant: -12),

            applyButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            applyButton.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            applyButton.widthAnchor.constraint(equalToConstant: 80)
        ])

        self.statusLabel = statusLabel
        return root
    }

    private func makeTab(title: String, view: NSView) -> NSTabViewItem {
        let item = NSTabViewItem(identifier: title)
        item.label = title
        item.view = view
        return item
    }

    private func makeGeneralTab() -> NSView {
        let checkbox = NSButton(
            checkboxWithTitle: "Monitor clipboard changes",
            target: nil,
            action: nil
        )
        checkbox.state = .on
        checkbox.setAccessibilityIdentifier("settings.monitoring")
        monitoringCheckbox = checkbox

        let note = NSTextField(wrappingLabelWithString:
            "Turning this off pauses new captures. Existing history is kept, and "
            + "pinned items remain available. Monitoring can also be paused from the menu bar."
        )
        note.font = NSFont.systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor

        let sensitiveCheckbox = NSButton(
            checkboxWithTitle: "Filter likely secrets (best effort)",
            target: nil,
            action: nil
        )
        sensitiveCheckbox.setAccessibilityIdentifier("settings.sensitiveFiltering")
        sensitiveFilteringCheckbox = sensitiveCheckbox

        let privacyNote = NSTextField(wrappingLabelWithString:
            "Concealed and transient pasteboard types are always ignored. Secret "
            + "filtering is heuristic and can miss sensitive content or hide legitimate clips."
        )
        privacyNote.font = NSFont.systemFont(ofSize: 11)
        privacyNote.textColor = .secondaryLabelColor

        return verticalStack([
            sectionTitle("Clipboard Monitoring"),
            checkbox,
            note,
            sectionTitle("Privacy"),
            sensitiveCheckbox,
            privacyNote
        ])
    }

    private func makeHistoryTab() -> NSView {
        let items = numberField()
        let days = numberField()
        items.setAccessibilityIdentifier("settings.historyItems")
        days.setAccessibilityIdentifier("settings.retentionDays")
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

        let note = NSTextField(wrappingLabelWithString:
            "Limits apply to unpinned items. Pinned items are always kept."
        )
        note.font = NSFont.systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor

        return verticalStack([
            sectionTitle("History"),
            labeledRow(title: "Maximum items", field: items),
            labeledRow(title: "Retention days", field: days),
            note,
            clearButton
        ])
    }

    private func makeExclusionsTab() -> NSView {
        let typeStack = NSStackView()
        typeStack.orientation = .vertical
        typeStack.alignment = .leading
        typeStack.spacing = 4

        for type in ClipboardContentType.allCases {
            let checkbox = NSButton(
                checkboxWithTitle: type.displayName,
                target: nil,
                action: nil
            )
            contentTypeCheckboxes[type] = checkbox
            typeStack.addArrangedSubview(checkbox)
        }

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

        let tableContainer = NSView()
        tableContainer.translatesAutoresizingMaskIntoConstraints = false
        tableContainer.heightAnchor.constraint(equalToConstant: 120).isActive = true
        tableContainer.addSubview(scroll)

        let emptyLabel = NSTextField(labelWithString: "No excluded applications")
        emptyLabel.font = NSFont.systemFont(ofSize: 11)
        emptyLabel.textColor = .tertiaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        tableContainer.addSubview(emptyLabel)
        bundleEmptyLabel = emptyLabel

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: tableContainer.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: tableContainer.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: tableContainer.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: tableContainer.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: tableContainer.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: tableContainer.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: tableContainer.leadingAnchor, constant: 8),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: tableContainer.trailingAnchor, constant: -8)
        ])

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

        let removeButton = NSButton(
            title: "Remove",
            target: self,
            action: #selector(removeBundleIdentifierTapped)
        )
        removeButton.bezelStyle = .rounded
        removeButton.controlSize = .small

        let addRow = NSStackView(views: [field, addButton, removeButton])
        addRow.orientation = .horizontal
        addRow.spacing = 6
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true

        let note = NSTextField(wrappingLabelWithString:
            "Excluded applications and content types are not captured. Existing history is unchanged."
        )
        note.font = NSFont.systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor

        return verticalStack([
            sectionTitle("Excluded Content Types"),
            typeStack,
            sectionTitle("Excluded Applications (bundle identifiers)"),
            tableContainer,
            addRow,
            note
        ])
    }

    private func makePopupTab() -> NSView {
        let limit = numberField()
        limit.setAccessibilityIdentifier("settings.popupItemLimit")
        popupLimitField = limit

        let closeCheckbox = NSButton(
            checkboxWithTitle: "Close popup after copying",
            target: nil,
            action: nil
        )
        closeCheckbox.setAccessibilityIdentifier("settings.popupClose")
        closeAfterSelectionCheckbox = closeCheckbox

        let compactCheckbox = NSButton(
            checkboxWithTitle: "Use compact rows",
            target: nil,
            action: nil
        )
        compactCheckbox.setAccessibilityIdentifier("settings.compactRows")
        compactRowsCheckbox = compactCheckbox

        return verticalStack([
            sectionTitle("Popup"),
            labeledRow(title: "Items shown", field: limit),
            closeCheckbox,
            sectionTitle("Appearance"),
            compactCheckbox
        ])
    }

    private func makeShortcutsTab() -> NSView {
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

        let note = NSTextField(wrappingLabelWithString:
            "Click a shortcut, then press a new combination. Escape cancels. "
            + "Changes apply when you click Apply."
        )
        note.font = NSFont.systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor

        return verticalStack([
            sectionTitle("Global Shortcuts"),
            labeledRow(title: "Show popup", view: popup),
            labeledRow(title: "Show manager", view: manager),
            note
        ])
    }

    private func sectionTitle(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.boldSystemFont(ofSize: 12)
        return label
    }

    private func numberField() -> NSTextField {
        let field = NSTextField()
        field.alignment = .right
        field.widthAnchor.constraint(equalToConstant: 80).isActive = true
        return field
    }

    private func labeledRow(title: String, field: NSTextField) -> NSView {
        labeledRow(title: title, view: field)
    }

    private func labeledRow(title: String, view: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.widthAnchor.constraint(equalToConstant: 140).isActive = true

        let row = NSStackView(views: [label, view])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func verticalStack(_ views: [NSView]) -> NSView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -18)
        ])
        return container
    }
}
