import AppKit
import ApplicationServices
import Carbon
import Foundation

protocol ClipboardPasting: AnyObject {
    func restore(_ item: ClipboardItem) throws
    func paste(_ item: ClipboardItem, targetBundleIdentifier: String?) throws
    func requestAccessibilityPermission()
}

protocol PastePermissionChecking {
    var isTrusted: Bool { get }
    func requestPermission()
}

extension PastePermissionChecking {
    /// Opens the Accessibility pane in System Settings without triggering a new
    /// system prompt. Used when the user explicitly asks to review permission.
    func openSystemSettings() {
        AccessibilitySettings.open()
    }
}

enum AccessibilitySettings {
    static func open() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}

/// The only source of truth for Accessibility trust is the system API.
/// Never cache this value: macOS updates TCC while the app is running, so the
/// result must be re-read after the app becomes active again.
struct SystemPastePermission: PastePermissionChecking {
    var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    func requestPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}

protocol PasteEventPosting {
    func postPasteKeystroke()
}

struct SystemPasteEventPoster: PasteEventPosting {
    func postPasteKeystroke() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyCodeV: CGKeyCode = 9

        guard let keyDown = CGEvent(
            keyboardEventSource: source,
            virtualKey: keyCodeV,
            keyDown: true
        ), let keyUp = CGEvent(
            keyboardEventSource: source,
            virtualKey: keyCodeV,
            keyDown: false
        ) else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

protocol PasteTargetActivating {
    func activateApplication(bundleIdentifier: String?)
}

struct WorkspacePasteTargetActivator: PasteTargetActivating {
    func activateApplication(bundleIdentifier: String?) {
        guard let bundleIdentifier = bundleIdentifier,
              let application = NSRunningApplication.runningApplications(
                  withBundleIdentifier: bundleIdentifier
              ).first else {
            return
        }
        application.unhide()
        application.activate(options: [.activateIgnoringOtherApps])
    }
}

protocol SecureInputChecking {
    var isSecureInputEnabled: Bool { get }
}

struct SystemSecureInput: SecureInputChecking {
    var isSecureInputEnabled: Bool {
        IsSecureEventInputEnabled()
    }
}

final class ClipboardPasteService: ClipboardPasting {
    private let writer: ClipboardItemWriting
    private let permission: PastePermissionChecking
    private let eventPoster: PasteEventPosting
    private let targetActivator: PasteTargetActivating
    private let secureInput: SecureInputChecking
    private let logger: Logging?
    private let activationDelay: TimeInterval
    private let postActivationDelay: TimeInterval
    private let schedule: (TimeInterval, @escaping () -> Void) -> Void

    init(
        writer: ClipboardItemWriting,
        permission: PastePermissionChecking = SystemPastePermission(),
        eventPoster: PasteEventPosting = SystemPasteEventPoster(),
        targetActivator: PasteTargetActivating = WorkspacePasteTargetActivator(),
        secureInput: SecureInputChecking = SystemSecureInput(),
        logger: Logging? = nil,
        activationDelay: TimeInterval = 0.08,
        postActivationDelay: TimeInterval = 0.12,
        schedule: @escaping (TimeInterval, @escaping () -> Void) -> Void = { delay, block in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: block)
        }
    ) {
        self.writer = writer
        self.permission = permission
        self.eventPoster = eventPoster
        self.targetActivator = targetActivator
        self.secureInput = secureInput
        self.logger = logger
        self.activationDelay = activationDelay
        self.postActivationDelay = postActivationDelay
        self.schedule = schedule
    }

    func restore(_ item: ClipboardItem) throws {
        try writer.write(item)
    }

    func paste(_ item: ClipboardItem, targetBundleIdentifier: String?) throws {
        // Check trust, but never trigger a system prompt from an ordinary paste.
        // Prompting belongs to an explicit user action (the permission banner or
        // Settings), otherwise macOS re-prompts on every failed paste attempt.
        guard permission.isTrusted else {
            logger?.log(
                LogEvent(
                    category: "paste",
                    name: "permission_required",
                    level: .warning,
                    values: ["permission": .identifier("accessibility")]
                )
            )
            throw AppError.permissionDenied(permission: "Accessibility")
        }

        guard !secureInput.isSecureInputEnabled else {
            logger?.log(
                LogEvent(
                    category: "paste",
                    name: "paste_blocked",
                    values: ["reason": .identifier("secure_input")]
                )
            )
            throw AppError.clipboardFailure(operation: "secure_input")
        }

        try writer.write(item)

        let delay = activationDelay
        schedule(delay) { [weak self] in
            guard let self = self else {
                return
            }
            self.targetActivator.activateApplication(bundleIdentifier: targetBundleIdentifier)
            // Give the target application a moment to become frontmost before
            // posting ⌘V; posting immediately after activation races the window
            // server and the keystroke lands in the wrong process.
            self.schedule(self.postActivationDelay) { [weak self] in
                guard let self = self else {
                    return
                }
                self.eventPoster.postPasteKeystroke()
                self.logger?.log(LogEvent(category: "paste", name: "paste_posted"))
            }
        }
    }

    func requestAccessibilityPermission() {
        permission.requestPermission()
    }
}
