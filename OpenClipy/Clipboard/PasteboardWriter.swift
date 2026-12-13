import AppKit
import Foundation

protocol ClipboardItemWriting: AnyObject {
    func write(_ item: ClipboardItem) throws
}

enum ClipboardDragPayload {
    static let historyItemType = NSPasteboard.PasteboardType("com.openclipy.history-item")

    static func pasteboardItem(
        for item: ClipboardItem,
        attachments: SynchronousAttachmentStoring
    ) -> NSPasteboardItem {
        let pasteboardItem = NSPasteboardItem()
        for representation in item.representations {
            guard let data = data(for: representation, attachments: attachments) else {
                continue
            }
            pasteboardItem.setData(
                data,
                forType: NSPasteboard.PasteboardType(rawValue: representation.pasteboardType)
            )
        }
        pasteboardItem.setString(item.id.uuidString, forType: historyItemType)
        return pasteboardItem
    }

    static func snapshots(from pasteboard: NSPasteboard) -> [ClipboardSnapshotItem] {
        let source = ClipboardSource(bundleIdentifier: nil, applicationName: "Drag & Drop")
        var snapshots: [ClipboardSnapshotItem] = []

        for item in pasteboard.pasteboardItems ?? [] {
            if let fileURL = fileURL(from: item) {
                snapshots.append(
                    ClipboardSnapshotItem(
                        representations: [
                            ClipboardSnapshotRepresentation(
                                pasteboardType: ClipboardTypeDetector.fileType,
                                data: Data(fileURL.absoluteString.utf8)
                            )
                        ],
                        source: source
                    )
                )
                continue
            }

            if let png = item.data(forType: .png) {
                snapshots.append(
                    ClipboardSnapshotItem(
                        representations: [
                            ClipboardSnapshotRepresentation(
                                pasteboardType: ClipboardTypeDetector.pngType,
                                data: png
                            )
                        ],
                        source: source
                    )
                )
                continue
            }

            if let tiff = item.data(forType: .tiff) {
                snapshots.append(
                    ClipboardSnapshotItem(
                        representations: [
                            ClipboardSnapshotRepresentation(
                                pasteboardType: ClipboardTypeDetector.tiffType,
                                data: tiff
                            )
                        ],
                        source: source
                    )
                )
                continue
            }

            if let string = item.string(forType: .string), !string.isEmpty {
                snapshots.append(
                    ClipboardSnapshotItem(
                        representations: [
                            ClipboardSnapshotRepresentation(
                                pasteboardType: ClipboardTypeDetector.textType,
                                data: Data(string.utf8)
                            )
                        ],
                        source: source
                    )
                )
            }
        }

        return snapshots
    }

    private static func fileURL(from item: NSPasteboardItem) -> URL? {
        if let plist = item.propertyList(forType: .fileURL) as? String,
           let url = URL(string: plist) {
            return url
        }
        if let string = item.string(forType: .fileURL),
           let url = URL(string: string) {
            return url
        }
        return nil
    }

    private static func data(
        for representation: ClipboardRepresentation,
        attachments: SynchronousAttachmentStoring
    ) -> Data? {
        switch representation.storageKind {
        case .inline, .reference:
            return representation.textValue.flatMap { $0.data(using: .utf8) }
        case .attachment:
            guard let path = representation.attachmentRelativePath else {
                return nil
            }
            return try? attachments.load(relativePath: path)
        }
    }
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
