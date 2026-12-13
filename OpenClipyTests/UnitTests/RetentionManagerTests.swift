import XCTest
@testable import OpenClipy

final class RetentionManagerTests: XCTestCase {
    private func entry(
        capturedAt: TimeInterval,
        isPinned: Bool = false,
        preview: String = "entry"
    ) -> ClipboardItem {
        ClipboardItem(
            primaryType: .text,
            previewText: preview,
            capturedAt: Date(timeIntervalSince1970: capturedAt),
            contentFingerprint: "fp-\(UUID().uuidString)",
            representations: [],
            isPinned: isPinned
        )
    }

    func testApprovedPolicyExemptsPinnedItemsByDefault() {
        XCTAssertTrue(RetentionPolicy.default.exemptPinnedItems)
        XCTAssertEqual(RetentionPolicy.default.maximumItemCount, 500)
        XCTAssertEqual(RetentionPolicy.default.maximumAge, 604_800)
    }

    func testAgeCleanupSkipsPinnedItemsWhenExempt() {
        let manager = RetentionManager(
            policy: RetentionPolicy(maximumItemCount: 10, maximumAge: 100)
        )
        let expiredUnpinned = entry(capturedAt: 0)
        let expiredPinned = entry(capturedAt: 0, isPinned: true)
        let recent = entry(capturedAt: 150)

        let removals = manager.entriesToRemove(
            from: [expiredUnpinned, expiredPinned, recent],
            now: Date(timeIntervalSince1970: 200)
        )

        XCTAssertEqual(removals.map { $0.id }, [expiredUnpinned.id])
    }

    func testAgeCleanupIncludesPinnedItemsWhenNotExempt() {
        let manager = RetentionManager(
            policy: RetentionPolicy(
                maximumItemCount: 10,
                maximumAge: 100,
                exemptPinnedItems: false
            )
        )
        let expiredUnpinned = entry(capturedAt: 0)
        let expiredPinned = entry(capturedAt: 0, isPinned: true)

        let removals = manager.entriesToRemove(
            from: [expiredUnpinned, expiredPinned],
            now: Date(timeIntervalSince1970: 200)
        )

        XCTAssertEqual(Set(removals.map { $0.id }), Set([expiredUnpinned.id, expiredPinned.id]))
    }

    func testCountLimitAppliesToUnpinnedItemsOnly() {
        let manager = RetentionManager(
            policy: RetentionPolicy(maximumItemCount: 2, maximumAge: 1_000)
        )
        let pinned = entry(capturedAt: 1, isPinned: true)
        let newest = entry(capturedAt: 400)
        let middle = entry(capturedAt: 300)
        let oldest = entry(capturedAt: 200)

        let removals = manager.entriesToRemove(
            from: [pinned, newest, middle, oldest],
            now: Date(timeIntervalSince1970: 500)
        )

        XCTAssertEqual(removals.map { $0.id }, [oldest.id])
    }

    func testCountLimitCountsPinnedItemsWhenNotExempt() {
        let manager = RetentionManager(
            policy: RetentionPolicy(
                maximumItemCount: 2,
                maximumAge: 1_000,
                exemptPinnedItems: false
            )
        )
        let pinnedOldest = entry(capturedAt: 100, isPinned: true)
        let newest = entry(capturedAt: 400)
        let middle = entry(capturedAt: 300)
        let oldest = entry(capturedAt: 200)

        let removals = manager.entriesToRemove(
            from: [pinnedOldest, newest, middle, oldest],
            now: Date(timeIntervalSince1970: 500)
        )

        XCTAssertEqual(Set(removals.map { $0.id }), Set([pinnedOldest.id, oldest.id]))
    }

    func testNoRemovalsWithinLimits() {
        let manager = RetentionManager(
            policy: RetentionPolicy(maximumItemCount: 10, maximumAge: 1_000)
        )
        let entries = [entry(capturedAt: 100), entry(capturedAt: 200)]

        XCTAssertTrue(
            manager.entriesToRemove(from: entries, now: Date(timeIntervalSince1970: 300)).isEmpty
        )
    }

    func testInvalidPolicyRemovesNothing() {
        let manager = RetentionManager(
            policy: RetentionPolicy(maximumItemCount: 0, maximumAge: 0)
        )

        XCTAssertTrue(
            manager.entriesToRemove(from: [entry(capturedAt: 0)], now: Date()).isEmpty
        )
    }

    func testOverlappingAgeAndCountRemovalsAreDeduplicated() {
        let manager = RetentionManager(
            policy: RetentionPolicy(maximumItemCount: 1, maximumAge: 50)
        )
        let entries = [
            entry(capturedAt: 0),
            entry(capturedAt: 10),
            entry(capturedAt: 100)
        ]

        let removals = manager.entriesToRemove(
            from: entries,
            now: Date(timeIntervalSince1970: 120)
        )

        XCTAssertEqual(removals.count, 2)
        XCTAssertEqual(Set(removals.map { $0.id }).count, 2)
    }
}
