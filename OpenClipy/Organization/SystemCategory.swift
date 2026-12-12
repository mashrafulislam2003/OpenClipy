import Foundation

enum SystemCategory: String, CaseIterable {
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

    var displayName: String {
        switch self {
        case .text:
            return "Text"
        case .richText:
            return "Rich Text"
        case .html:
            return "HTML"
        case .image:
            return "Image"
        case .link:
            return "Link"
        case .file:
            return "File"
        case .color:
            return "Color"
        case .code:
            return "Code"
        case .email:
            return "Email"
        case .phone:
            return "Phone"
        }
    }

    var clipboardCategory: ClipboardCategory {
        ClipboardCategory(key: rawValue, displayName: displayName)
    }
}

struct CategoryClassification: Equatable {
    let primary: SystemCategory?
    let alternates: [SystemCategory]

    static let uncategorized = CategoryClassification(primary: nil, alternates: [])

    var allCategories: [SystemCategory] {
        guard let primary = primary else {
            return alternates
        }
        return [primary] + alternates
    }

    var primaryKey: String? {
        primary?.rawValue
    }
}
