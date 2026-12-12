import Foundation

struct RetentionPolicy: Equatable {
    static let defaultMaximumItemCount = 500
    static let defaultMaximumAge: TimeInterval = 7 * 24 * 60 * 60

    static let `default` = RetentionPolicy(
        maximumItemCount: defaultMaximumItemCount,
        maximumAge: defaultMaximumAge
    )

    let maximumItemCount: Int
    let maximumAge: TimeInterval
    let exemptPinnedItems: Bool

    init(
        maximumItemCount: Int,
        maximumAge: TimeInterval,
        exemptPinnedItems: Bool = true
    ) {
        self.maximumItemCount = maximumItemCount
        self.maximumAge = maximumAge
        self.exemptPinnedItems = exemptPinnedItems
    }

    var isValid: Bool {
        maximumItemCount > 0 && maximumAge > 0
    }

    func validated() throws -> RetentionPolicy {
        guard maximumItemCount > 0 else {
            throw RetentionPolicyError.nonPositiveItemCount
        }
        guard maximumAge > 0 else {
            throw RetentionPolicyError.nonPositiveAge
        }
        return self
    }

    func isAgeExceeded(for capturedAt: Date, now: Date) -> Bool {
        guard maximumAge > 0 else {
            return false
        }
        return now.timeIntervalSince(capturedAt) > maximumAge
    }
}

enum RetentionPolicyError: Error, Equatable {
    case nonPositiveItemCount
    case nonPositiveAge
}
