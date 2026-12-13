import Foundation

enum SearchMatcher {
    static func matchesFilters(
        _ item: ClipboardItem,
        filters: SearchFilters,
        now: Date
    ) -> Bool {
        if !filters.contentTypes.isEmpty {
            guard let type = item.primaryType, filters.contentTypes.contains(type) else {
                return false
            }
        }

        if let range = filters.dateRange, !range.contains(item.capturedAt, now: now) {
            return false
        }

        if !filters.categoryKeys.isEmpty {
            guard let categoryKey = item.categoryKey,
                  filters.categoryKeys.contains(categoryKey) else {
                return false
            }
        }

        if !filters.applicationIdentifiers.isEmpty {
            let identifiers = [item.source.bundleIdentifier, item.source.applicationName]
                .compactMap { $0 }
            guard identifiers.contains(where: { filters.applicationIdentifiers.contains($0) }) else {
                return false
            }
        }

        return true
    }

    static func score(for item: ClipboardItem, query: String) -> Int? {
        let needle = SearchNormalization.folded(query)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else {
            return 0
        }

        let haystack = SearchNormalization.folded(
            [item.previewText, item.notes]
                .compactMap { $0 }
                .joined(separator: " ")
        )
        guard !haystack.isEmpty else {
            return nil
        }

        if haystack == needle {
            return 1_000
        }

        if haystack.hasPrefix(needle) {
            return 900
        }

        if matchesAtWordBoundary(haystack: haystack, needle: needle) {
            return 800
        }

        if haystack.contains(needle) {
            return 700
        }

        if let fuzzy = fuzzyScore(haystack: haystack, needle: needle) {
            return fuzzy
        }

        return nil
    }

    static func search(
        _ items: [ClipboardItem],
        query: SearchQuery,
        now: Date = Date(),
        limit: Int = 50
    ) -> [ClipboardItem] {
        guard limit > 0 else {
            return []
        }

        let trimmed = query.trimmedText
        var matched: [(item: ClipboardItem, score: Int)] = []

        for item in items {
            guard matchesFilters(item, filters: query.filters, now: now) else {
                continue
            }

            if trimmed.isEmpty {
                matched.append((item, 0))
                continue
            }

            if let score = score(for: item, query: trimmed) {
                matched.append((item, score))
            }
        }

        matched.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            if lhs.item.capturedAt != rhs.item.capturedAt {
                return lhs.item.capturedAt > rhs.item.capturedAt
            }
            return lhs.item.id.uuidString > rhs.item.id.uuidString
        }

        return matched.prefix(limit).map { $0.item }
    }

    private static func matchesAtWordBoundary(haystack: String, needle: String) -> Bool {
        var searchStart = haystack.startIndex

        while let range = haystack.range(of: needle, range: searchStart..<haystack.endIndex) {
            if range.lowerBound == haystack.startIndex {
                return true
            }

            let previous = haystack[haystack.index(before: range.lowerBound)]
            if previous == " " || previous.isWhitespace || previous.isPunctuation {
                return true
            }

            searchStart = range.upperBound
        }

        return false
    }

    private static func fuzzyScore(haystack: String, needle: String) -> Int? {
        guard needle.count >= 2 else {
            return nil
        }

        var haystackIndex = haystack.startIndex
        var matched = 0
        var gaps = 0

        for character in needle {
            var found = false
            while haystackIndex < haystack.endIndex {
                if haystack[haystackIndex] == character {
                    found = true
                    haystackIndex = haystack.index(after: haystackIndex)
                    break
                }
                gaps += 1
                haystackIndex = haystack.index(after: haystackIndex)
            }

            guard found else {
                return nil
            }
            matched += 1
        }

        let score = 300 + matched * 20 - min(gaps, 200)
        return max(1, score)
    }
}
