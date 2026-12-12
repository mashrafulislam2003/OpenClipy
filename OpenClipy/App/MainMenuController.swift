import AppKit

final class MainMenuController: NSObject {
    var onShowPopup: (() -> Void)?
    var onShowManager: (() -> Void)?
    var onShowSettings: (() -> Void)?

    private var installedMenu: NSMenu?

    func install() {
        let menu = buildMainMenu()
        installedMenu = menu
        NSApp.mainMenu = menu
        if let windowMenu = menu.items.first(where: { $0.title == "Window" })?.submenu {
            NSApp.windowsMenu = windowMenu
        }
    }

    func uninstall() {
        if NSApp.mainMenu === installedMenu {
            NSApp.mainMenu = nil
        }
        installedMenu = nil
    }

    func buildMainMenu() -> NSMenu {
        let mainMenu = NSMenu()
        mainMenu.addItem(makeApplicationMenuItem())
        mainMenu.addItem(makeEditMenuItem())
        mainMenu.addItem(makeViewMenuItem())
        mainMenu.addItem(makeWindowMenuItem())
        mainMenu.addItem(makeHelpMenuItem())
        return mainMenu
    }

    private func makeApplicationMenuItem() -> NSMenuItem {
        let appName = AppInfo.mainBundle().name
        let root = NSMenuItem(title: appName, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: appName)

        let about = NSMenuItem(
            title: "About \(appName)",
            action: #selector(showAboutPanel),
            keyEquivalent: ""
        )
        about.target = self
        menu.addItem(about)
        menu.addItem(.separator())

        let settings = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())

        menu.addItem(menuItem(title: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), key: "h"))
        menu.addItem(
            menuItem(
                title: "Hide Others",
                action: #selector(NSApplication.hideOtherApplications(_:)),
                key: "h",
                modifiers: [.command, .option]
            )
        )
        menu.addItem(
            menuItem(
                title: "Show All",
                action: #selector(NSApplication.unhideAllApplications(_:)),
                key: ""
            )
        )
        menu.addItem(.separator())
        menu.addItem(
            menuItem(
                title: "Quit \(appName)",
                action: #selector(NSApplication.terminate(_:)),
                key: "q"
            )
        )

        root.submenu = menu
        return root
    }

    private func makeEditMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let menu = NSMenu(title: "Edit")

        menu.addItem(menuItem(title: "Undo", action: Selector(("undo:")), key: "z"))
        menu.addItem(
            menuItem(
                title: "Redo",
                action: Selector(("redo:")),
                key: "z",
                modifiers: [.command, .shift]
            )
        )
        menu.addItem(.separator())
        menu.addItem(menuItem(title: "Cut", action: #selector(NSText.cut(_:)), key: "x"))
        menu.addItem(menuItem(title: "Copy", action: #selector(NSText.copy(_:)), key: "c"))
        menu.addItem(menuItem(title: "Paste", action: #selector(NSText.paste(_:)), key: "v"))
        menu.addItem(menuItem(title: "Delete", action: #selector(NSText.delete(_:)), key: ""))
        menu.addItem(menuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), key: "a"))

        root.submenu = menu
        return root
    }

    private func makeViewMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "View", action: nil, keyEquivalent: "")
        let menu = NSMenu(title: "View")

        let popup = NSMenuItem(title: "Show Quick Popup", action: #selector(showPopup), keyEquivalent: "")
        popup.target = self
        menu.addItem(popup)

        let manager = NSMenuItem(
            title: "Show Clipboard Manager",
            action: #selector(showManager),
            keyEquivalent: ""
        )
        manager.target = self
        menu.addItem(manager)

        root.submenu = menu
        return root
    }

    private func makeWindowMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        let menu = NSMenu(title: "Window")

        menu.addItem(menuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), key: "m"))
        menu.addItem(menuItem(title: "Zoom", action: #selector(NSWindow.performZoom(_:)), key: ""))
        menu.addItem(.separator())
        menu.addItem(
            menuItem(
                title: "Bring All to Front",
                action: #selector(NSApplication.arrangeInFront(_:)),
                key: ""
            )
        )

        root.submenu = menu
        return root
    }

    private func makeHelpMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "Help", action: nil, keyEquivalent: "")
        let menu = NSMenu(title: "Help")

        let shortcuts = NSMenuItem(
            title: "OpenClipy Help",
            action: #selector(showHelp),
            keyEquivalent: "?"
        )
        shortcuts.target = self
        menu.addItem(shortcuts)

        root.submenu = menu
        return root
    }

    private func menuItem(
        title: String,
        action: Selector,
        key: String,
        modifiers: NSEvent.ModifierFlags = [.command]
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty {
            item.keyEquivalentModifierMask = modifiers
        }
        item.target = nil
        return item
    }

    @objc private func showAboutPanel() {
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func openSettings() {
        onShowSettings?()
    }

    @objc private func showPopup() {
        onShowPopup?()
    }

    @objc private func showManager() {
        onShowManager?()
    }

    @objc private func showHelp() {
        let alert = NSAlert()
        alert.messageText = "OpenClipy Help"
        alert.informativeText = """
        Open the quick popup with ⌥⌘V and paste an item with Return.
        Copy to the clipboard with ⌘C, pin with ⌘P, and close with Escape.
        Open this manager from the menu bar or with ⌥⌘M.
        """
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
