import Foundation

struct ClipboardSource: Equatable {
    let bundleIdentifier: String?
    let applicationName: String?

    static let unknown = ClipboardSource()

    init(bundleIdentifier: String? = nil, applicationName: String? = nil) {
        self.bundleIdentifier = bundleIdentifier
        self.applicationName = applicationName
    }
}

struct ClipboardRepresentation: Equatable {
    enum StorageKind: String, Codable {
        case inline
        case attachment
        case reference
    }

    let id: UUID
    let pasteboardType: String
    let storageKind: StorageKind
    let textValue: String?
    let attachmentRelativePath: String?
    let byteCount: Int

    init(
        id: UUID = UUID(),
        pasteboardType: String,
        storageKind: StorageKind,
        textValue: String? = nil,
        attachmentRelativePath: String? = nil,
        byteCount: Int = 0
    ) {
        self.id = id
        self.pasteboardType = pasteboardType
        self.storageKind = storageKind
        self.textValue = textValue
        self.attachmentRelativePath = attachmentRelativePath
        self.byteCount = byteCount
    }
}

struct ClipboardFileMetadata: Equatable {
    let isDirectory: Bool
    let fileExtension: String?
    let byteCount: Int64?

    init(isDirectory: Bool, fileExtension: String?, byteCount: Int64?) {
        self.isDirectory = isDirectory
        self.fileExtension = fileExtension
        self.byteCount = byteCount
    }
}

struct ClipboardItem: Equatable {
    let id: UUID
    let primaryType: ClipboardContentType?
    let previewText: String?
    let source: ClipboardSource
    let capturedAt: Date
    let contentFingerprint: String
    let representations: [ClipboardRepresentation]
    var isPinned: Bool
    var categoryKey: String?
    var lastUsedAt: Date?
    var collectionIDs: [UUID]
    var tagIDs: [UUID]
    var notes: String?
    var imageWidth: Int?
    var imageHeight: Int?
    var fileMetadata: ClipboardFileMetadata?
    var isScreenshot: Bool
    var shortcut: HotKey?

    init(
        id: UUID = UUID(),
        primaryType: ClipboardContentType?,
        previewText: String? = nil,
        source: ClipboardSource = .unknown,
        capturedAt: Date,
        contentFingerprint: String,
        representations: [ClipboardRepresentation],
        isPinned: Bool = false,
        categoryKey: String? = nil,
        lastUsedAt: Date? = nil,
        collectionIDs: [UUID] = [],
        tagIDs: [UUID] = [],
        notes: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        fileMetadata: ClipboardFileMetadata? = nil,
        isScreenshot: Bool = false,
        shortcut: HotKey? = nil
    ) {
        self.id = id
        self.primaryType = primaryType
        self.previewText = previewText
        self.source = source
        self.capturedAt = capturedAt
        self.contentFingerprint = contentFingerprint
        self.representations = representations
        self.isPinned = isPinned
        self.categoryKey = categoryKey
        self.lastUsedAt = lastUsedAt
        self.collectionIDs = collectionIDs
        self.tagIDs = tagIDs
        self.notes = notes
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.fileMetadata = fileMetadata
        self.isScreenshot = isScreenshot
        self.shortcut = shortcut
    }

    func representation(ofType pasteboardType: String) -> ClipboardRepresentation? {
        representations.first { $0.pasteboardType == pasteboardType }
    }

    var hasBinaryAttachment: Bool {
        representations.contains { $0.storageKind == .attachment }
    }
}
