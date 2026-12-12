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
