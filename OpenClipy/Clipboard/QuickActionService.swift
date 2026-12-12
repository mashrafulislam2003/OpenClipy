import AppKit
import Foundation

enum ColorCopyFormat {
    case hex
    case rgb
    case hsl
}

protocol QuickActionProviding: AnyObject {
    func copyPlainText(_ text: String) throws
    func openURL(_ url: URL)
    func revealFile(_ url: URL)
    func copyImageAsPNG(_ item: ClipboardItem) throws
    func copyColor(_ info: ColorInfo, format: ColorCopyFormat) throws
}

protocol WorkspaceOpening {
    func open(_ url: URL)
    func reveal(_ url: URL)
}

struct SystemWorkspaceOpener: WorkspaceOpening {
    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

final class QuickActionService: QuickActionProviding {
    private let pasteboard: NSPasteboard
    private let attachments: SynchronousAttachmentStoring
    private let opener: WorkspaceOpening

    init(
        pasteboard: NSPasteboard = .general,
        attachments: SynchronousAttachmentStoring,
        opener: WorkspaceOpening = SystemWorkspaceOpener()
    ) {
        self.pasteboard = pasteboard
        self.attachments = attachments
        self.opener = opener
    }

    func copyPlainText(_ text: String) throws {
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            throw AppError.clipboardFailure(operation: "copy_text")
        }
    }

    func openURL(_ url: URL) {
        opener.open(url)
    }

    func revealFile(_ url: URL) {
        opener.reveal(url)
    }

    func copyImageAsPNG(_ item: ClipboardItem) throws {
        let pngData = try imageDataAsPNG(for: item)
        pasteboard.clearContents()
        guard let pasteboardItem = NSPasteboardItem(pasteboardPropertyList: pngData, ofType: .png) else {
            throw AppError.clipboardFailure(operation: "copy_image")
        }
        guard pasteboard.writeObjects([pasteboardItem]) else {
            throw AppError.clipboardFailure(operation: "copy_image")
        }
    }

    func copyColor(_ info: ColorInfo, format: ColorCopyFormat) throws {
        let value: String
        switch format {
        case .hex:
            value = info.hexString
        case .rgb:
            value = info.rgbString
        case .hsl:
            value = info.hslString
        }
        try copyPlainText(value)
    }

    private func imageDataAsPNG(for item: ClipboardItem) throws -> Data {
        for representation in item.representations {
            guard representation.pasteboardType == ClipboardTypeDetector.pngType
                || representation.pasteboardType == ClipboardTypeDetector.tiffType else {
                continue
            }

            let data: Data?
            switch representation.storageKind {
            case .attachment:
                guard let path = representation.attachmentRelativePath else {
                    continue
                }
                data = try attachments.load(relativePath: path)
            case .inline, .reference:
                data = representation.textValue.flatMap { $0.data(using: .utf8) }
            }

            guard let imageData = data else {
                continue
            }

            if representation.pasteboardType == ClipboardTypeDetector.pngType {
                return imageData
            }

            if let converted = convertToPNG(imageData) {
                return converted
            }
        }

        throw AppError.clipboardFailure(operation: "copy_image")
    }

    private func convertToPNG(_ data: Data) -> Data? {
        guard let image = NSImage(data: data),
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else {
            return nil
        }
        return bitmap.representation(using: .png, properties: [:])
    }
}
