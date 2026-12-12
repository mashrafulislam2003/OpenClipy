import Foundation

enum SearchDateRange: Equatable {
    case lastHour
    case lastDay
    case lastWeek
    case lastMonth
    case custom(from: Date, to: Date)

    var title: String {
        switch self {
        case .lastHour:
            return "Last hour"
        case .lastDay:
            return "Last 24 hours"
        case .lastWeek:
            return "Last 7 days"
        case .lastMonth:
            return "Last 30 days"
        case .custom:
            return "Custom range"
        }
    }

    func bounds(now: Date) -> (from: Date, to: Date) {
        switch self {
        case .lastHour:
            return (now.addingTimeInterval(-3_600), now)
        case .lastDay:
            return (now.addingTimeInterval(-86_400), now)
        case .lastWeek:
            return (now.addingTimeInterval(-604_800), now)
        case .lastMonth:
            return (now.addingTimeInterval(-2_592_000), now)
        case .custom(let from, let to):
            return (from, to)
        }
    }

    func contains(_ date: Date, now: Date) -> Bool {
        let bounds = bounds(now: now)
        return date >= bounds.from && date <= bounds.to
    }
}

struct SearchFilters: Equatable {
    var contentTypes: Set<ClipboardContentType> = []
    var dateRange: SearchDateRange?
    var applicationIdentifiers: Set<String> = []
    var tagNames: Set<String> = []
    var collectionIDs: Set<UUID> = []
    var categoryKeys: Set<String> = []

    var isEmpty: Bool {
        contentTypes.isEmpty
            && dateRange == nil
            && applicationIdentifiers.isEmpty
            && tagNames.isEmpty
            && collectionIDs.isEmpty
            && categoryKeys.isEmpty
    }
}

enum SearchNormalization {
    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func tagKey(_ name: String) -> String {
        folded(name).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
