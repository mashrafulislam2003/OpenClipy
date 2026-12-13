import Foundation

enum ManagerCategory: String, CaseIterable {
    case all
    case screenshots
    case text
    case links
    case colors
    case email
    case phone
    case images
    case videos
    case snippets
    case folders
    case files
    case shortcuts
    case notes
    case pinned

    var title: String {
        switch self {
        case .all:
            return "All"
        case .screenshots:
            return "Screenshots"
        case .text:
            return "Text"
        case .links:
            return "Links"
        case .colors:
            return "Colors"
        case .email:
            return "Email"
        case .phone:
            return "Phone"
        case .images:
            return "Images"
        case .videos:
            return "Videos"
        case .snippets:
            return "Snippets"
        case .folders:
            return "Folders"
        case .files:
            return "Files"
        case .shortcuts:
            return "Shortcuts"
        case .notes:
            return "Notes"
        case .pinned:
            return "Pinned"
        }
    }

    var contentType: ClipboardContentType? {
        switch self {
        case .text:
            return .text
        case .links:
            return .link
        case .colors:
            return .color
        case .images, .screenshots:
            return .image
        case .folders, .files, .videos:
            return .file
        case .all, .email, .phone, .snippets, .shortcuts, .notes, .pinned:
            return nil
        }
    }

    var systemCategory: SystemCategory? {
        switch self {
        case .text:
            return .text
        case .links:
            return .link
        case .colors:
            return .color
        case .images, .screenshots:
            return .image
        case .folders, .files, .videos:
            return .file
        case .email:
            return .email
        case .phone:
            return .phone
        case .snippets:
            return .code
        case .all, .shortcuts, .notes, .pinned:
            return nil
        }
    }

    var isPatternCategory: Bool {
        self == .email || self == .phone || self == .snippets
    }

    func matches(_ item: ClipboardItem) -> Bool {
        switch self {
        case .all:
            return true
        case .screenshots:
            return item.isScreenshot
        case .text:
            guard let type = item.primaryType,
                  type == .text || type == .richText || type == .html else {
                return false
            }
            return !["code", "email", "phone", "link"].contains(item.categoryKey ?? "")
        case .links:
            return item.primaryType == .link || item.categoryKey == "link"
        case .colors:
            return item.primaryType == .color
        case .email:
            return item.categoryKey == "email"
        case .phone:
            return item.categoryKey == "phone"
        case .images:
            return item.primaryType == .image && !item.isScreenshot
        case .videos:
            return Self.isVideo(item)
        case .snippets:
            return item.categoryKey == "code"
        case .folders:
            return item.primaryType == .file && item.fileMetadata?.isDirectory == true
        case .files:
            return item.primaryType == .file
                && item.fileMetadata?.isDirectory != true
                && !Self.isVideo(item)
        case .shortcuts:
            return item.shortcut != nil
        case .notes:
            return item.notes?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        case .pinned:
            return item.isPinned
        }
    }

    static let videoExtensions: Set<String> = [
        "mov", "mp4", "m4v", "avi", "mkv", "webm", "flv", "wmv", "mpg", "mpeg", "3gp"
    ]

    static func isVideo(_ item: ClipboardItem) -> Bool {
        guard item.primaryType == .file,
              let fileExtension = item.fileMetadata?.fileExtension?.lowercased() else {
            return false
        }
        return videoExtensions.contains(fileExtension)
    }
}

enum ManagerFilter {
    static func items(_ items: [ClipboardItem], in category: ManagerCategory) -> [ClipboardItem] {
        items.filter { category.matches($0) }
    }

    static func counts(_ items: [ClipboardItem]) -> [ManagerCategory: Int] {
        var counts: [ManagerCategory: Int] = [:]
        for category in ManagerCategory.allCases {
            counts[category] = items.reduce(into: 0) { result, item in
                if category.matches(item) {
                    result += 1
                }
            }
        }
        return counts
    }
}

enum ManagerSidebarRow: Equatable {
    case category(ManagerCategory)
    case header(String)
    case collection(ClipboardCollection)
    case tag(ClipboardTag)
}
