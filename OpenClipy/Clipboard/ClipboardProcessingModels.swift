import Foundation

struct ProcessedRepresentation: Equatable {
    let pasteboardType: String
    let content: Data
    let byteCount: Int

    init(pasteboardType: String, content: Data) {
        self.pasteboardType = pasteboardType
        self.content = content
        self.byteCount = content.count
    }
}

struct ClipboardThumbnail: Equatable {
    let pngData: Data
    let pixelWidth: Int
    let pixelHeight: Int
}

struct ClipboardContentMetadata: Equatable {
    let byteSize: Int
    let representationCount: Int
    let characterCount: Int?
    let imagePixelWidth: Int?
    let imagePixelHeight: Int?
    let fileReferenceCount: Int?
    let fileReferences: [FileReferenceInfo]
    let colorHex: String?
    let processedAt: Date
}

enum ClipboardProcessingWarning: String, Equatable, Hashable {
    case unreadableText
    case unreadableRichText
    case unreadableHTML
    case unreadableImage
    case unreadableColor
    case invalidURL
    case invalidFileReference
}

struct ProcessedClipboardContent: Equatable {
    let primaryType: ClipboardContentType?
    let previewText: String?
    let representations: [ProcessedRepresentation]
    let metadata: ClipboardContentMetadata
    let thumbnail: ClipboardThumbnail?
    let warnings: [ClipboardProcessingWarning]
}

enum ClipboardProcessingOutcome: Equatable {
    case processed(ProcessedClipboardContent)
    case duplicate
    case empty
}

protocol ClipboardProcessing {
    func process(_ snapshot: ClipboardSnapshotItem) -> ProcessedClipboardContent
}
