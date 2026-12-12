import AppKit
import Foundation

protocol ClipboardItemWriting: AnyObject {
    func write(_ item: ClipboardItem) throws
}

final class GeneralPasteboardWriter: ClipboardWriting, ClipboardItemWriting {
    var didWriteChangeCount: ((Int) -> Void)?

    private let pasteboard: NSPasteboard
    private let attachments: SynchronousAttachmentStoring

    init(
        pasteboard: NSPasteboard = .general,
        attachments: SynchronousAttachmentStoring
    ) {
        self.pasteboard = pasteboard
        self.attachments = attachments
    }

    func write(_ item: ClipboardItem) throws {
        guard !item.representations.isEmpty else {
            throw AppError.clipboardFailure(operation: "empty_item")
        }

        let pasteboardItem = NSPasteboardItem()
        var wroteAny = false

        for representation in item.representations {
            guard let data = data(for: representation) else {
                continue
            }

            let type = NSPasteboard.PasteboardType(rawValue: representation.pasteboardType)
            if pasteboardItem.setData(data, forType: type) {
                wroteAny = true
            }
        }

        guard wroteAny else {
            throw AppError.clipboardFailure(operation: "unrestorable_item")
        }

        pasteboard.clearContents()
        guard pasteboard.writeObjects([pasteboardItem]) else {
            throw AppError.clipboardFailure(operation: "write_pasteboard")
        }
        didWriteChangeCount?(pasteboard.changeCount)
    }

    func write(representations: [ClipboardSnapshotRepresentation]) throws {
        guard !representations.isEmpty else {
            throw AppError.clipboardFailure(operation: "empty_item")
        }

        let pasteboardItem = NSPasteboardItem()
        for representation in representations {
            let type = NSPasteboard.PasteboardType(rawValue: representation.pasteboardType)
            _ = pasteboardItem.setData(representation.data, forType: type)
        }

        pasteboard.clearContents()
        guard pasteboard.writeObjects([pasteboardItem]) else {
            throw AppError.clipboardFailure(operation: "write_pasteboard")
        }
        didWriteChangeCount?(pasteboard.changeCount)
    }

    private func data(for representation: ClipboardRepresentation) -> Data? {
        switch representation.storageKind {
        case .inline:
            return representation.textValue.flatMap { $0.data(using: .utf8) }
        case .attachment:
            guard let path = representation.attachmentRelativePath else {
                return nil
            }
            return try? attachments.load(relativePath: path)
        case .reference:
            return representation.textValue.flatMap { $0.data(using: .utf8) }
        }
    }
}
