import Foundation

struct PopupItemViewModel: Equatable {
    let id: UUID
    let item: ClipboardItem
    let title: String
    let subtitle: String
    let typeBadge: String
    let isPinned: Bool
}

enum PopupFormatting {
    static let titleLimit = 80

    static func viewModel(
        for item: ClipboardItem,
        now: Date = Date()
    ) -> PopupItemViewModel {
        PopupItemViewModel(
            id: item.id,
            item: item,
            title: title(for: item),
            subtitle: subtitle(for: item, now: now),
            typeBadge: badge(for: item.primaryType),
            isPinned: item.isPinned
        )
    }

    static func viewModels(
        for items: [ClipboardItem],
        now: Date = Date()
    ) -> [PopupItemViewModel] {
        items.map { viewModel(for: $0, now: now) }
    }

    static func title(for item: ClipboardItem) -> String {
        let source = item.previewText?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")

        guard let text = source, !text.isEmpty else {
            return placeholderTitle(for: item.primaryType)
        }

        if text.count <= titleLimit {
            return text
        }
        return String(text.prefix(titleLimit)) + "…"
    }

    static func subtitle(for item: ClipboardItem, now: Date = Date()) -> String {
        var parts: [String] = []

        if item.isPinned {
            parts.append("Pinned")
        }
        parts.append(displayType(for: item))
        parts.append(relativeTimestamp(from: item.capturedAt, now: now))

        if !item.collectionIDs.isEmpty {
            let count = item.collectionIDs.count
            parts.append("\(count) collection\(count == 1 ? "" : "s")")
        }

        if !item.tagIDs.isEmpty {
            let count = item.tagIDs.count
            parts.append("\(count) tag\(count == 1 ? "" : "s")")
        }

        if let application = item.source.applicationName, !application.isEmpty {
            parts.append(application)
        }

        return parts.joined(separator: " · ")
    }

    static func displayType(for item: ClipboardItem) -> String {
        if item.categoryKey == SystemCategory.code.rawValue {
            if let text = item.previewText {
                let language = CodeLanguageDetector.detect(in: text)
                if language != .unknown {
                    return "Code · \(language.displayName)"
                }
            }
            return "Code"
        }
        return item.primaryType?.displayName ?? "Clipboard"
    }

    static func badge(for type: ClipboardContentType?) -> String {
        switch type {
        case .text:
            return "TXT"
        case .richText:
            return "RTF"
        case .html:
            return "HTM"
        case .image:
            return "IMG"
        case .link:
            return "URL"
        case .file:
            return "FIL"
        case .color:
            return "CLR"
        case nil:
            return "?"
        }
    }

    static func cardTitle(for item: ClipboardItem) -> String {
        switch item.primaryType {
        case .file:
            return fileName(for: item) ?? "File reference"
        case .image:
            return "Image"
        case .color:
            return "Color"
        case .link, .text, .richText, .html, nil:
            let firstLine = item.previewText?
                .split(separator: "\n", omittingEmptySubsequences: true)
                .first
                .map(String.init)?
                .trimmingCharacters(in: .whitespaces)
            guard let line = firstLine, !line.isEmpty else {
                return placeholderTitle(for: item.primaryType)
            }
            let limit = 70
            return line.count <= limit ? line : String(line.prefix(limit)) + "…"
        }
    }

    static func cardPreview(for item: ClipboardItem) -> String {
        switch item.primaryType {
        case .image:
            if let width = item.imageWidth, let height = item.imageHeight {
                return "\(width) × \(height) px"
            }
            return "Image preview"
        case .file:
            return item.fileMetadata?.isDirectory == true ? "Folder" : "File reference"
        case .color:
            return "Color swatch"
        case .link:
            if let text = item.previewText, let host = URL(string: text)?.host {
                return host
            }
            return item.previewText ?? "Web link"
        case .text, .richText, .html, nil:
            guard let text = item.previewText else {
                return ""
            }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            let remainder = lines.dropFirst().joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !remainder.isEmpty {
                let limit = 120
                return remainder.count <= limit ? remainder : String(remainder.prefix(limit)) + "…"
            }
            let collapsed = text
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
            let limit = 120
            return collapsed.count <= limit ? collapsed : String(collapsed.prefix(limit)) + "…"
        }
    }

    static func cardMetadata(for item: ClipboardItem, now: Date = Date()) -> String {
        var parts: [String] = []
        if item.isPinned {
            parts.append("Pinned")
        }
        parts.append(item.primaryType?.displayName ?? "Clipboard")
        parts.append(relativeTimestamp(from: item.capturedAt, now: now))
        if let application = item.source.applicationName, !application.isEmpty {
            parts.append(application)
        }
        return parts.joined(separator: "  ·  ")
    }

    static func previewTitle(for item: ClipboardItem) -> String {
        if item.primaryType == .file, let name = fileName(for: item) {
            return name
        }
        if item.primaryType == .image, let summary = imageSummary(for: item) {
            return summary
        }
        guard let text = item.previewText?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty else {
            return placeholderTitle(for: item.primaryType)
        }
        let limit = 420
        return text.count <= limit ? text : String(text.prefix(limit)) + "…"
    }

    static func previewMetadata(for item: ClipboardItem, now: Date = Date()) -> String {
        var parts: [String] = []
        parts.append(item.isPinned ? "Pinned" : (item.primaryType?.displayName ?? "Clipboard"))
        parts.append(relativeTimestamp(from: item.capturedAt, now: now))
        if let application = item.source.applicationName, !application.isEmpty {
            parts.append(application)
        }
        if !item.collectionIDs.isEmpty {
            parts.append("\(item.collectionIDs.count) collection\(item.collectionIDs.count == 1 ? "" : "s")")
        }
        if !item.tagIDs.isEmpty {
            parts.append("\(item.tagIDs.count) tag\(item.tagIDs.count == 1 ? "" : "s")")
        }
        return parts.joined(separator: "  ·  ")
    }

    static func previewDetail(for item: ClipboardItem) -> String {
        switch item.primaryType {
        case .image:
            var parts: [String] = []
            if let width = item.imageWidth, let height = item.imageHeight {
                parts.append("\(width) × \(height) px")
            }
            if let bytes = item.representations.map(\.byteCount).max(), bytes > 0 {
                parts.append(byteSize(bytes))
            }
            return parts.joined(separator: "  ·  ")
        case .file:
            var parts: [String] = []
            if item.fileMetadata?.isDirectory == true {
                parts.append("Folder")
            }
            if let ext = item.fileMetadata?.fileExtension, !ext.isEmpty {
                parts.append(ext.uppercased())
            }
            if let bytes = item.fileMetadata?.byteCount, bytes > 0 {
                parts.append(byteSize(Int(bytes)))
            }
            return parts.joined(separator: "  ·  ")
        case .link:
            if let text = item.previewText,
               let host = URL(string: text)?.host, !host.isEmpty {
                return host
            }
            return "Web link"
        case .text, .richText, .html:
            guard let text = item.previewText, !text.isEmpty else {
                return ""
            }
            let characters = text.count
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).count
            return "\(characters) characters  ·  \(lines) line\(lines == 1 ? "" : "s")"
        case .color, nil:
            return ""
        }
    }

    private static func fileName(for item: ClipboardItem) -> String? {
        guard let path = item.previewText?.trimmingCharacters(in: .whitespacesAndNewlines),
              !path.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    private static func imageSummary(for item: ClipboardItem) -> String? {
        if let width = item.imageWidth, let height = item.imageHeight {
            return "Image · \(width) × \(height)"
        }
        return "Image"
    }

    private static func byteSize(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    static func placeholderTitle(for type: ClipboardContentType?) -> String {
        switch type {
        case .image:
            return "Image"
        case .file:
            return "File reference"
        case .color:
            return "Color"
        case .link:
            return "Link"
        case .richText:
            return "Rich text"
        case .html:
            return "HTML content"
        case .text, nil:
            return "Clipboard item"
        }
    }

    static func relativeTimestamp(from date: Date, now: Date = Date()) -> String {
        let interval = now.timeIntervalSince(date)

        guard interval >= 60 else {
            return "just now"
        }

        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = interval < 3_600 ? [.minute] : [.hour, .minute, .day]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 1
        formatter.includesApproximationPhrase = false

        let formatted = formatter.string(from: interval)
        return formatted.map { "\($0) ago" } ?? "just now"
    }
}
