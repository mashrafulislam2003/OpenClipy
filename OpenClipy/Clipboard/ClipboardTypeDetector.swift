import Foundation

struct ClipboardTypeDetector {
    static let fileType = "public.file-url"
    static let urlType = "public.url"
    static let htmlType = "public.html"
    static let rtfType = "public.rtf"
    static let pngType = "public.png"
    static let tiffType = "public.tiff"
    static let colorType = "com.apple.cocoa.pasteboard.color"
    static let textType = "public.utf8-plain-text"
    static let legacyStringType = "NSStringPboardType"

    func type(for snapshot: ClipboardSnapshotItem) -> ClipboardContentType? {
        let types = Set(snapshot.representations.map { $0.pasteboardType })

        if types.contains(Self.fileType) {
            return .file
        }
        if types.contains(Self.urlType) {
            return .link
        }
        if types.contains(Self.htmlType) {
            return .html
        }
        if types.contains(Self.rtfType) {
            return .richText
        }
        if types.contains(Self.pngType) || types.contains(Self.tiffType) {
            return .image
        }
        if types.contains(Self.colorType) {
            return .color
        }
        if types.contains(Self.textType) || types.contains(Self.legacyStringType) {
            return .text
        }
        return nil
    }

    func previewText(for snapshot: ClipboardSnapshotItem, limit: Int = 200) -> String? {
        let candidates = [Self.textType, Self.legacyStringType]

        for pasteboardType in candidates {
            guard let representation = snapshot.representations.first(where: {
                $0.pasteboardType == pasteboardType
            }) else {
                continue
            }
            guard let text = String(data: representation.data, encoding: .utf8) else {
                continue
            }
            if text.count <= limit {
                return text
            }
            return String(text.prefix(max(0, limit)))
        }

        return nil
    }
}
