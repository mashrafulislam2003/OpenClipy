import Foundation

enum ClipboardContentType: String, Codable, CaseIterable {
    case text
    case richText
    case html
    case image
    case link
    case file
    case color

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
        }
    }

    var isTextual: Bool {
        switch self {
        case .text, .richText, .html, .link:
            return true
        case .image, .file, .color:
            return false
        }
    }
}
