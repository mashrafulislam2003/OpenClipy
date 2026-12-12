import Foundation

struct RetentionManager {
    let policy: RetentionPolicy

    init(policy: RetentionPolicy = .default) {
        self.policy = policy
    }

    func entriesToRemove(from entries: [ClipboardItem], now: Date) -> [ClipboardItem] {
        guard policy.isValid else {
            return []
        }

        let sorted = entries.sorted { lhs, rhs in
            if lhs.capturedAt == rhs.capturedAt {
                return lhs.id.uuidString > rhs.id.uuidString
            }
            return lhs.capturedAt > rhs.capturedAt
        }

        let ageEligible = policy.exemptPinnedItems ? sorted.filter { !$0.isPinned } : sorted
        let expiredIDs = Set(
            ageEligible
                .filter { policy.isAgeExceeded(for: $0.capturedAt, now: now) }
                .map { $0.id }
        )

        var removals = sorted.filter { expiredIDs.contains($0.id) }
        let survivors = sorted.filter { !expiredIDs.contains($0.id) }
        let countEligible = policy.exemptPinnedItems ? survivors.filter { !$0.isPinned } : survivors

        if countEligible.count > policy.maximumItemCount {
            removals.append(contentsOf: countEligible.dropFirst(policy.maximumItemCount))
        }

        var seen = Set<UUID>()
        return removals.filter { seen.insert($0.id).inserted }
    }
}
