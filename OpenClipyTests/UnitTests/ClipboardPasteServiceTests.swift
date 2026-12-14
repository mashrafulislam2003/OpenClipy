import AppKit
import XCTest
@testable import OpenClipy

private final class PasteEventLog {
    var events: [String] = []
}

private final class FakePermission: PastePermissionChecking {
    var isTrusted = true
    private(set) var requestCount = 0

    func requestPermission() {
        requestCount += 1
    }
}

private final class FakePoster: PasteEventPosting {
    let log: PasteEventLog

    init(log: PasteEventLog) {
        self.log = log
    }

    func postPasteKeystroke() {
        log.events.append("post")
    }
}

private final class FakeActivator: PasteTargetActivating {
    let log: PasteEventLog
    private(set) var targets: [String?] = []

    init(log: PasteEventLog) {
        self.log = log
    }

    func activateApplication(bundleIdentifier: String?) {
        targets.append(bundleIdentifier)
        log.events.append("activate")
    }
}

private final class FakeSecureInput: SecureInputChecking {
    var isSecureInputEnabled = false
}

private final class FakePasteWriter: ClipboardItemWriting {
    let log: PasteEventLog
    private(set) var written: [ClipboardItem] = []
    var error: Error?

    init(log: PasteEventLog) {
        self.log = log
    }

    func write(_ item: ClipboardItem) throws {
        if let error = error {
            throw error
        }
        written.append(item)
        log.events.append("write")
    }
}

final class ClipboardPasteServiceTests: XCTestCase {
    private var log: PasteEventLog!
    private var permission: FakePermission!
    private var poster: FakePoster!
    private var activator: FakeActivator!
    private var secureInput: FakeSecureInput!
    private var writer: FakePasteWriter!
    private var service: ClipboardPasteService!

    private func item() -> ClipboardItem {
        ClipboardItem(
            primaryType: .text,
            previewText: "hello",
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp",
            representations: [
                ClipboardRepresentation(
                    pasteboardType: ClipboardTypeDetector.textType,
                    storageKind: .inline,
                    textValue: "hello",
                    byteCount: 5
                )
            ]
        )
    }

    override func setUp() {
        super.setUp()
        log = PasteEventLog()
        permission = FakePermission()
        poster = FakePoster(log: log)
        activator = FakeActivator(log: log)
        secureInput = FakeSecureInput()
        writer = FakePasteWriter(log: log)
        service = ClipboardPasteService(
            writer: writer,
            permission: permission,
            eventPoster: poster,
            targetActivator: activator,
            secureInput: secureInput,
            schedule: { _, block in block() }
        )
    }

    func testRestoreWritesWithoutPasting() throws {
        try service.restore(item())

        XCTAssertEqual(log.events, ["write"])
        XCTAssertEqual(poster.log.events, ["write"])
        XCTAssertTrue(activator.targets.isEmpty)
    }

    func testPasteWritesActivatesAndPosts() throws {
        try service.paste(item(), targetBundleIdentifier: "com.example.target")

        XCTAssertEqual(log.events, ["write", "activate", "post"])
        XCTAssertEqual(activator.targets, ["com.example.target"])
    }

    func testNilTargetStillPosts() throws {
        try service.paste(item(), targetBundleIdentifier: nil)

        XCTAssertEqual(log.events, ["write", "activate", "post"])
        XCTAssertEqual(activator.targets, [nil])
    }

    func testMissingPermissionThrowsWithoutRepeatedPrompting() {
        permission.isTrusted = false

        XCTAssertThrowsError(try service.paste(item(), targetBundleIdentifier: "com.example")) { error in
            guard case .permissionDenied(let permission) = error as? AppError else {
                return XCTFail("Expected permission denied, got \(error)")
            }
            XCTAssertEqual(permission, "Accessibility")
        }

        // A paste attempt must not trigger the system prompt; prompting is an
        // explicit user action so macOS does not ask again on every paste.
        XCTAssertEqual(permission.requestCount, 0)
        XCTAssertTrue(log.events.isEmpty)
    }

    func testSecureInputBlocksPaste() {
        secureInput.isSecureInputEnabled = true

        XCTAssertThrowsError(try service.paste(item(), targetBundleIdentifier: "com.example")) { error in
            guard case .clipboardFailure(let operation) = error as? AppError else {
                return XCTFail("Expected clipboard failure")
            }
            XCTAssertEqual(operation, "secure_input")
        }

        XCTAssertTrue(log.events.isEmpty)
    }

    func testRestoreFailurePropagates() {
        writer.error = AppError.clipboardFailure(operation: "test")

        XCTAssertThrowsError(try service.restore(item()))
        XCTAssertThrowsError(try service.paste(item(), targetBundleIdentifier: nil))
    }

    func testExplicitPermissionRequest() {
        service.requestAccessibilityPermission()
        XCTAssertEqual(permission.requestCount, 1)
    }

    func testCommandShortcutsTriggerCopyAndSearchCallbacks() throws {
        let panel = QuickPopupPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        var copied = 0
        var searched = 0
        panel.onCopyShortcut = { copied += 1 }
        panel.onSearchShortcut = { searched += 1 }

        let commandC = try XCTUnwrap(NSEvent.keyEvent(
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
        panel.keyDown(with: commandC)
        XCTAssertEqual(copied, 1)

        let commandF = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "f",
            charactersIgnoringModifiers: "f",
            isARepeat: false,
            keyCode: 3
        ))
        panel.keyDown(with: commandF)
        XCTAssertEqual(searched, 1)
        XCTAssertEqual(copied, 1)
    }

    func testPastePreservesEveryRepresentation() throws {
        let representations = [
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.textType,
                storageKind: .inline,
                textValue: "plain",
                byteCount: 5
            ),
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.rtfType,
                storageKind: .inline,
                textValue: "{\\rtf1 rich}",
                byteCount: 12
            ),
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.htmlType,
                storageKind: .inline,
                textValue: "<b>html</b>",
                byteCount: 11
            ),
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.urlType,
                storageKind: .inline,
                textValue: "https://example.com",
                byteCount: 19
            ),
            ClipboardRepresentation(
                pasteboardType: ClipboardTypeDetector.pngType,
                storageKind: .attachment,
                attachmentRelativePath: "Attachments/test.png",
                byteCount: 4
            )
        ]
        let richItem = ClipboardItem(
            primaryType: .text,
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "rich",
            representations: representations
        )

        try service.paste(richItem, targetBundleIdentifier: "com.example.target")

        XCTAssertEqual(writer.written.first?.representations, representations)
        XCTAssertEqual(log.events, ["write", "activate", "post"])
    }

    func testReturnOptionReturnAndKeypadEnterTriggerPaste() throws {
        let panel = QuickPopupPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        var pasted = 0
        var cancelled = 0
        panel.onPaste = { pasted += 1 }
        panel.onCancel = { cancelled += 1 }

        func keyEvent(modifiers: NSEvent.ModifierFlags, keyCode: UInt16) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "\r",
                charactersIgnoringModifiers: "\r",
                isARepeat: false,
                keyCode: keyCode
            ))
        }

        panel.keyDown(with: try keyEvent(modifiers: [], keyCode: 36))
        XCTAssertEqual(pasted, 1)

        panel.keyDown(with: try keyEvent(modifiers: [.option], keyCode: 36))
        XCTAssertEqual(pasted, 2)

        panel.keyDown(with: try keyEvent(modifiers: [], keyCode: 76))
        XCTAssertEqual(pasted, 3)
        XCTAssertEqual(cancelled, 0)
    }
}
