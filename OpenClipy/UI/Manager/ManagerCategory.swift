import Foundation

enum ManagerCategory: String, CaseIterable {
    case all
    case pinned
    case text
    case richText
    case html
    case image
    case link
    case file
    case color
    case code
    case email
    case phone

    var title: String {
        switch self {
        case .all:
            return "All Items"
        case .pinned:
            return "Pinned"
        case .text:
            return "Text"
        case .richText:
            return "Rich Text"
        case .html:
            return "HTML"
        case .image:
            return "Images"
        case .link:
            return "Links"
        case .file:
            return "Files"
        case .color:
            return "Colors"
        case .code:
            return "Code"
        case .email:
            return "Email"
        case .phone:
            return "Phone"
        }
    }

    var contentType: ClipboardContentType? {
        switch self {
        case .text:
            return .text
        case .richText:
            return .richText
        case .html:
            return .html
        case .image:
            return .image
        case .link:
            return .link
        case .file:
            return .file
        case .color:
            return .color
        case .all, .pinned, .code, .email, .phone:
            return nil
        }
    }

    var systemCategory: SystemCategory? {
        SystemCategory(rawValue: rawValue)
    }

    var isPatternCategory: Bool {
        self == .code || self == .email || self == .phone
    }

    func matches(_ item: ClipboardItem) -> Bool {
        switch self {
        case .all:
            return true
        case .pinned:
            return item.isPinned
        case .code, .email, .phone:
            return item.categoryKey == rawValue
        case .text, .richText, .html, .image, .link, .file, .color:
            guard item.primaryType == contentType else {
                return false
            }
            if let categoryKey = item.categoryKey, categoryKey != rawValue {
                return false
            }
            return true
        }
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
