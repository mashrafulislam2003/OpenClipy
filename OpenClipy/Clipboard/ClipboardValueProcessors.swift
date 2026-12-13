import AppKit
import Foundation

enum URLInspector {
    static func urls(in data: Data) -> [URL] {
        for candidate in stringCandidates(in: data) {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: trimmed), url.scheme != nil else {
                continue
            }
            return [url]
        }
        return []
    }

    private static func stringCandidates(in data: Data) -> [String] {
        var candidates: [String] = []

        if let text = TextDecoder.decode(data) {
            candidates.append(text)
        }

        if let plist = try? PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: nil
        ) {
            if let value = plist as? String {
                candidates.append(value)
            } else if let values = plist as? [String] {
                candidates.append(contentsOf: values)
            }
        }

        return candidates
    }
}

struct FileReferenceInfo: Equatable {
    let url: URL
    let displayName: String
    let isDirectory: Bool
    let exists: Bool
    let byteCount: Int64?
}

enum FileReferenceInspector {
    static func references(
        in data: Data,
        fileManager: FileManager = .default
    ) -> [FileReferenceInfo] {
        var pathStrings: [String] = []

        if let text = TextDecoder.decode(data), !text.isEmpty {
            pathStrings.append(text)
        } else if let plist = try? PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: nil
        ) as? [String] {
            pathStrings = plist
        }

        return pathStrings.compactMap { pathString in
            let trimmed = pathString.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: trimmed), url.isFileURL else {
                return nil
            }

            var isDirectory: ObjCBool = false
            let exists = fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory)
            var byteCount: Int64?
            if exists, !isDirectory.boolValue,
               let attributes = try? fileManager.attributesOfItem(atPath: url.path),
               let size = attributes[.size] as? NSNumber {
                byteCount = size.int64Value
            }
            return FileReferenceInfo(
                url: url,
                displayName: url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent,
                isDirectory: exists ? isDirectory.boolValue : false,
                exists: exists,
                byteCount: byteCount
            )
        }
    }
}

struct ColorInfo: Equatable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    var hexString: String {
        let components = [red, green, blue].map { value -> Int in
            Int((min(max(value, 0), 1) * 255).rounded())
        }
        return String(format: "#%02x%02x%02x", components[0], components[1], components[2])
    }
}

enum ColorInspector {
    static func color(from data: Data) -> ColorInfo? {
        let color: NSColor?
        if let parsed = NSColor(pasteboardPropertyList: data, ofType: .color) {
            color = parsed
        } else if let unarchived = try? NSKeyedUnarchiver.unarchivedObject(
            ofClass: NSColor.self,
            from: data
        ) {
            color = unarchived
        } else {
            color = nil
        }

        guard let resolved = color?.usingColorSpace(.sRGB) else {
            return nil
        }

        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)

        return ColorInfo(
            red: Double(red),
            green: Double(green),
            blue: Double(blue),
            alpha: Double(alpha)
        )
    }
}
