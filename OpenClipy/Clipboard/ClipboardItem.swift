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
        tagIDs: [UUID] = []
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
    }

    func representation(ofType pasteboardType: String) -> ClipboardRepresentation? {
        representations.first { $0.pasteboardType == pasteboardType }
    }

    var hasBinaryAttachment: Bool {
        representations.contains { $0.storageKind == .attachment }
    }
}
