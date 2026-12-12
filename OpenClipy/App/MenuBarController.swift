import AppKit

final class MenuBarController {
    var onOpenPopup: (() -> Void)?
    var onOpenManager: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onQuit: (() -> Void)?

    private var statusItem: NSStatusItem?

    func install() {
        guard statusItem == nil else {
            return
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.title = "OC"
        item.button?.setAccessibilityLabel("OpenClipy menu")

        let menu = NSMenu()
        menu.addItem(makeItem(title: "Open Clipboard Popup", action: #selector(openPopup), keyEquivalent: ""))
        menu.addItem(makeItem(title: "Open OpenClipy", action: #selector(openManager), keyEquivalent: ""))
        menu.addItem(makeItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(makeItem(title: "Quit OpenClipy", action: #selector(quit), keyEquivalent: "q"))
        item.menu = menu

        statusItem = item
    }

    func uninstall() {
        guard let item = statusItem else {
            return
        }

        NSStatusBar.system.removeStatusItem(item)
        statusItem = nil
    }

    private func makeItem(title: String, action: Selector, keyEquivalent: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        return item
    }

    @objc private func openPopup() {
        onOpenPopup?()
    }

    @objc private func openManager() {
        onOpenManager?()
    }

    @objc private func openSettings() {
        onOpenSettings?()
    }

    @objc private func quit() {
        onQuit?()
    }
}
