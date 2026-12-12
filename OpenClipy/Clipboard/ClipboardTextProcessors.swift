import AppKit
import Foundation

enum TextDecoder {
    static func decode(_ data: Data) -> String? {
        if let text = String(data: data, encoding: .utf8) {
            return text
        }
        if let text = String(data: data, encoding: .utf16) {
            return text
        }
        return nil
    }
}

enum HTMLTextExtractor {
    static func plainText(from html: String) -> String {
        var output = ""
        var index = html.startIndex
        var ignoringContent = false
        var ignoredTagName = ""

        while index < html.endIndex {
            let character = html[index]

            if character == "<" {
                guard let closing = html[index...].firstIndex(of: ">") else {
                    break
                }

                let tagContent = html[html.index(after: index)..<closing]
                let tagName = tagContent
                    .drop(while: { $0 == "/" })
                    .prefix(while: { $0.isLetter || $0.isNumber })
                    .lowercased()

                if ignoringContent {
                    if tagContent.hasPrefix("/"), tagName == ignoredTagName {
                        ignoringContent = false
                    }
                } else if tagName == "script" || tagName == "style" {
                    if !tagContent.hasPrefix("/") {
                        ignoringContent = true
                        ignoredTagName = tagName
                    }
                } else if !tagContent.isEmpty, !tagContent.hasPrefix("/") {
                    output.append(" ")
                }

                index = html.index(after: closing)
                continue
            }

            if character == "&", let semicolon = html[index...].prefix(9).firstIndex(of: ";") {
                let entity = String(html[html.index(after: index)..<semicolon]).lowercased()
                if let decoded = decodeEntity(entity) {
                    output.append(decoded)
                    index = html.index(after: semicolon)
                    continue
                }
            }

            if !ignoringContent {
                output.append(character)
            }
            index = html.index(after: index)
        }

        return collapseWhitespace(output)
    }

    private static func decodeEntity(_ entity: String) -> Character? {
        switch entity {
        case "nbsp":
            return " "
        case "amp":
            return "&"
        case "lt":
            return "<"
        case "gt":
            return ">"
        case "quot":
            return "\""
        case "apos", "#39":
            return "'"
        default:
            break
        }

        if entity.hasPrefix("#") {
            let numberText = String(entity.dropFirst())
            if let value = UInt32(numberText), let scalar = UnicodeScalar(value) {
                return Character(scalar)
            }
        }

        return nil
    }

    private static func collapseWhitespace(_ text: String) -> String {
        var result = ""
        var pendingSpace = false

        for character in text {
            if character.isWhitespace {
                pendingSpace = !result.isEmpty
                continue
            }
            if pendingSpace {
                result.append(" ")
                pendingSpace = false
            }
            result.append(character)
        }

        return result
    }
}

enum RichTextExtractor {
    static func plainText(from rtf: Data) -> String? {
        guard let attributed = try? NSAttributedString(
            data: rtf,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        ) else {
            return nil
        }

        let text = attributed.string
        return text.isEmpty ? nil : text
    }
}
