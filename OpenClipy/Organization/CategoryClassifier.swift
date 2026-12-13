import Foundation

protocol Categorizing {
    func classify(contentType: ClipboardContentType?, previewText: String?) -> CategoryClassification
}

final class CategoryClassifier: Categorizing, Classifying {
    func classification(for item: ClipboardItem) -> CategoryClassification {
        classify(contentType: item.primaryType, previewText: item.previewText)
    }

    func classify(
        contentType: ClipboardContentType?,
        previewText: String?
    ) -> CategoryClassification {
        switch contentType {
        case .image:
            return single(.image)
        case .file:
            return single(.file)
        case .color:
            return single(.color)
        case .richText:
            return single(.richText)
        case .html:
            return single(.html)
        case .link:
            return classifyLink(previewText: previewText)
        case .text:
            return classifyText(previewText ?? "")
        case nil:
            return .uncategorized
        }
    }

    private func classifyLink(previewText: String?) -> CategoryClassification {
        let text = (previewText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("mailto:") {
            return CategoryClassification(primary: .email, alternates: [.link])
        }
        return single(.link)
    }

    private func classifyText(_ rawText: String) -> CategoryClassification {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return single(.text)
        }

        var detected = Set<SystemCategory>()

        if looksLikeCode(text) {
            detected.insert(.code)
        }

        if text.lowercased().hasPrefix("mailto:") {
            detected.insert(.email)
            detected.insert(.link)
        } else {
            if containsURL(text) {
                detected.insert(.link)
            }
            if containsEmail(text) {
                detected.insert(.email)
            }
        }

        if containsPhoneNumber(text) {
            detected.insert(.phone)
        }

        guard !detected.isEmpty else {
            return single(.text)
        }

        let primary: SystemCategory
        if detected.contains(.code) {
            primary = .code
        } else if detected.contains(.link) {
            primary = .link
        } else if detected.contains(.email) {
            primary = .email
        } else if detected.contains(.phone) {
            primary = .phone
        } else {
            primary = .text
        }

        let alternates = SystemCategory.allCases.filter {
            $0 != primary && detected.contains($0)
        }

        return CategoryClassification(primary: primary, alternates: alternates)
    }

    private func single(_ category: SystemCategory) -> CategoryClassification {
        CategoryClassification(primary: category, alternates: [])
    }

    private func containsEmail(_ text: String) -> Bool {
        text.range(
            of: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}",
            options: .regularExpression
        ) != nil
    }

    private func containsURL(_ text: String) -> Bool {
        text.range(
            of: "(https?://|www\\.)[^\\s]+",
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    private func containsPhoneNumber(_ text: String) -> Bool {
        guard let match = text.range(
            of: "\\+?\\(?\\d[\\d\\s().-]{5,}\\d",
            options: .regularExpression
        ) else {
            return false
        }

        let candidate = text[match]
        let digits = candidate.filter { $0.isNumber }
        guard digits.count >= 7, digits.count <= 15 else {
            return false
        }

        if candidate.range(
            of: "\\d{4}-\\d{1,2}-\\d{1,2}",
            options: .regularExpression
        ) != nil {
            return false
        }

        let hasFormatting = candidate.contains("+")
            || candidate.contains("-")
            || candidate.contains(" ")
            || candidate.contains("(")

        return hasFormatting || digits.count >= 10
    }

    static let screenshotBundleIdentifiers: Set<String> = [
        "com.apple.screencapture",
        "pl.maketheweb.cleanshotx",
        "com.techsmith.snagit",
        "com.techsmith.snagit.capture",
        "com.raycast.macos"
    ]

    static let screenshotNameMarkers = [
        "screenshot", "screen shot", "cleanshot", "snagit", "snip"
    ]

    static func isScreenshot(
        snapshot: ClipboardSnapshotItem,
        fileReferences: [FileReferenceInfo]
    ) -> Bool {
        if let bundleIdentifier = snapshot.source.bundleIdentifier?.lowercased(),
           screenshotBundleIdentifiers.contains(bundleIdentifier) {
            return true
        }
        if let applicationName = snapshot.source.applicationName?.lowercased(),
           screenshotNameMarkers.contains(where: { applicationName.contains($0) }) {
            return true
        }
        return fileReferences.contains { reference in
            let name = reference.displayName.lowercased()
            return screenshotNameMarkers.contains(where: { name.contains($0) })
        }
    }

    private func looksLikeCode(_ text: String) -> Bool {
        let hasBraces = text.contains("{") && text.contains("}")
        let hasCall = text.contains("();")
        let hasIndentation = text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .contains { line in
                line.hasPrefix("  ") || line.hasPrefix("\t")
            }

        let keywords = [
            "func ", "def ", "class ", "struct ", "import ",
            "let ", "var ", "const ", "return ", "if (", "for (",
            "while (", "#include", "console.log(", "print("
        ]
        let keywordHits = keywords.filter { text.contains($0) }.count

        var score = 0
        if hasBraces {
            score += 2
        }
        if hasCall {
            score += 1
        }
        if hasIndentation {
            score += 1
        }
        score += min(keywordHits, 2)
        if text.contains(";") {
            score += 1
        }
        if text.contains("=>") || text.contains("->") {
            score += 1
        }
        if text.contains("//") || text.contains("/*") || text.contains("#include") {
            score += 1
        }

        let structural = hasBraces
            || hasCall
            || (hasIndentation && text.contains("\n"))
            || (keywordHits > 0 && (text.contains(":") || text.contains("=")))

        return score >= 3 && structural
    }
}
