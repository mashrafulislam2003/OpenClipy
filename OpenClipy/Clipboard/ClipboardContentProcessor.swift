import Foundation

final class ClipboardContentProcessor: ClipboardProcessing {
    private let typeDetector: ClipboardTypeDetector
    private let previewLimit: Int
    private let thumbnailMaxPixelSize: Int
    private let fileManager: FileManager
    private let now: () -> Date

    init(
        typeDetector: ClipboardTypeDetector = ClipboardTypeDetector(),
        previewLimit: Int = 200,
        thumbnailMaxPixelSize: Int = ThumbnailGenerator.defaultMaxPixelSize,
        fileManager: FileManager = .default,
        now: @escaping () -> Date = Date.init
    ) {
        self.typeDetector = typeDetector
        self.previewLimit = max(0, previewLimit)
        self.thumbnailMaxPixelSize = thumbnailMaxPixelSize
        self.fileManager = fileManager
        self.now = now
    }

    func process(_ snapshot: ClipboardSnapshotItem) -> ProcessedClipboardContent {
        var warnings: [ClipboardProcessingWarning] = []

        var plainText: String?
        var richText: String?
        var htmlText: String?
        var imageInfo: ImageInfo?
        var thumbnail: ClipboardThumbnail?
        var firstURL: URL?
        var fileReferences: [FileReferenceInfo] = []
        var colorInfo: ColorInfo?

        for representation in snapshot.representations {
            switch representation.pasteboardType {
            case ClipboardTypeDetector.textType, ClipboardTypeDetector.legacyStringType:
                if let text = TextDecoder.decode(representation.data) {
                    if plainText == nil {
                        plainText = text
                    }
                } else {
                    warnings.append(.unreadableText)
                }

            case ClipboardTypeDetector.rtfType:
                if let text = RichTextExtractor.plainText(from: representation.data) {
                    if richText == nil {
                        richText = text
                    }
                } else {
                    warnings.append(.unreadableRichText)
                }

            case ClipboardTypeDetector.htmlType:
                if let html = TextDecoder.decode(representation.data) {
                    let text = HTMLTextExtractor.plainText(from: html)
                    if !text.isEmpty, htmlText == nil {
                        htmlText = text
                    }
                } else {
                    warnings.append(.unreadableHTML)
                }

            case ClipboardTypeDetector.pngType, ClipboardTypeDetector.tiffType:
                if imageInfo == nil {
                    if let info = ImageInspector.inspect(representation.data) {
                        imageInfo = info
                        thumbnail = ThumbnailGenerator.makeThumbnail(
                            from: representation.data,
                            maxPixelSize: thumbnailMaxPixelSize
                        )
                    } else {
                        warnings.append(.unreadableImage)
                    }
                }

            case ClipboardTypeDetector.urlType:
                let urls = URLInspector.urls(in: representation.data)
                if firstURL == nil, let url = urls.first {
                    firstURL = url
                } else if urls.isEmpty {
                    warnings.append(.invalidURL)
                }

            case ClipboardTypeDetector.fileType:
                let references = FileReferenceInspector.references(
                    in: representation.data,
                    fileManager: fileManager
                )
                if fileReferences.isEmpty {
                    fileReferences = references
                }
                if references.isEmpty {
                    warnings.append(.invalidFileReference)
                }

            case ClipboardTypeDetector.colorType:
                if colorInfo == nil {
                    if let info = ColorInspector.color(from: representation.data) {
                        colorInfo = info
                    } else {
                        warnings.append(.unreadableColor)
                    }
                }

            default:
                break
            }
        }

        let selectedText = plainText ?? richText ?? htmlText
        var previewSource: String?
        if let selectedText = selectedText {
            previewSource = selectedText
        } else if let url = firstURL {
            previewSource = url.absoluteString
        } else if !fileReferences.isEmpty {
            previewSource = fileReferences.map { $0.displayName }.joined(separator: ", ")
        } else if let colorInfo = colorInfo {
            previewSource = colorInfo.hexString
        }

        let metadata = ClipboardContentMetadata(
            byteSize: snapshot.representations.reduce(0) { $0 + $1.data.count },
            representationCount: snapshot.representations.count,
            characterCount: selectedText?.count,
            imagePixelWidth: imageInfo?.pixelWidth,
            imagePixelHeight: imageInfo?.pixelHeight,
            fileReferenceCount: fileReferences.isEmpty ? nil : fileReferences.count,
            fileReferences: fileReferences,
            colorHex: colorInfo?.hexString,
            processedAt: now()
        )

        let representations = snapshot.representations.map {
            ProcessedRepresentation(pasteboardType: $0.pasteboardType, content: $0.data)
        }

        return ProcessedClipboardContent(
            primaryType: typeDetector.type(for: snapshot),
            previewText: previewSource.map { truncate($0) },
            representations: representations,
            metadata: metadata,
            thumbnail: thumbnail,
            warnings: uniqueWarnings(warnings)
        )
    }

    private func truncate(_ text: String) -> String {
        guard text.count > previewLimit else {
            return text
        }
        return String(text.prefix(previewLimit))
    }

    private func uniqueWarnings(_ warnings: [ClipboardProcessingWarning]) -> [ClipboardProcessingWarning] {
        var seen = Set<ClipboardProcessingWarning>()
        return warnings.filter { seen.insert($0).inserted }
    }
}
