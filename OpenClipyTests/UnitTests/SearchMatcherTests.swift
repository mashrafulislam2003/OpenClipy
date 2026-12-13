import XCTest
@testable import OpenClipy

final class SearchMatcherTests: XCTestCase {
    private func item(
        _ preview: String?,
        type: ClipboardContentType = .text,
        capturedAt: TimeInterval = 1_000,
        application: String? = "Example",
        bundleIdentifier: String? = "com.example"
    ) -> ClipboardItem {
        ClipboardItem(
            primaryType: type,
            previewText: preview,
            source: ClipboardSource(
                bundleIdentifier: bundleIdentifier,
                applicationName: application
            ),
            capturedAt: Date(timeIntervalSince1970: capturedAt),
            contentFingerprint: "fp-\(preview ?? "nil")-\(capturedAt)",
            representations: []
        )
    }

    func testNormalizationFoldsCaseAndDiacritics() {
        XCTAssertEqual(SearchNormalization.folded("Café"), "cafe")
        XCTAssertEqual(SearchNormalization.tagKey("  Work Stuff "), "work stuff")
    }

    func testRankingPrefersExactThenPrefixThenWordThenSubstring() {
        let items = [
            item("say hello"),
            item("hello world"),
            item("hello"),
            item("othello")
        ]

        let results = SearchMatcher.search(
            items,
            query: SearchQuery(text: "hello"),
            limit: 10
        )

        XCTAssertEqual(results.map { $0.previewText }, ["hello", "hello world", "say hello", "othello"])
    }

    func testCaseAndDiacriticInsensitiveSearch() {
        let results = SearchMatcher.search(
            [item("Crème Brûlée")],
            query: SearchQuery(text: "creme brulee"),
            limit: 10
        )
        XCTAssertEqual(results.count, 1)
    }

    func testSearchesItemNotes() {
        var noted = item("unrelated preview")
        noted.notes = "Remember the launch checklist"
        let results = SearchMatcher.search(
            [noted, item("launch elsewhere")],
            query: SearchQuery(text: "checklist"),
            limit: 10
        )
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.notes, "Remember the launch checklist")
    }

    func testFuzzySubsequenceMatches() {
        let results = SearchMatcher.search(
            [item("clipboard history"), item("unrelated")],
            query: SearchQuery(text: "clphst"),
            limit: 10
        )
        XCTAssertEqual(results.map { $0.previewText }, ["clipboard history"])
    }

    func testSingleCharacterUsesSubstringMatchingOnly() {
        XCTAssertEqual(SearchMatcher.score(for: item("clipboard"), query: "c"), 900)
        XCTAssertNil(SearchMatcher.score(for: item("alpha"), query: "z"))
    }

    func testNoMatch() {
        XCTAssertTrue(
            SearchMatcher.search(
                [item("alpha")],
                query: SearchQuery(text: "zzz"),
                limit: 10
            ).isEmpty
        )
    }

    func testEmptyQueryReturnsAllInRecencyOrder() {
        let items = [item("older", capturedAt: 1), item("newer", capturedAt: 2)]
        let results = SearchMatcher.search(items, query: SearchQuery(text: ""), limit: 10)

        XCTAssertEqual(results.map { $0.previewText }, ["newer", "older"])
    }

    func testLimitIsApplied() {
        let items = (0..<5).map { item("item \($0)", capturedAt: TimeInterval($0)) }
        XCTAssertEqual(SearchMatcher.search(items, query: SearchQuery(text: ""), limit: 2).count, 2)
        XCTAssertTrue(SearchMatcher.search(items, query: SearchQuery(text: ""), limit: 0).isEmpty)
    }

    func testContentTypeFilter() {
        let items = [item("text", type: .text), item("image", type: .image)]
        var filters = SearchFilters()
        filters.contentTypes = [.image]

        let results = SearchMatcher.search(
            items,
            query: SearchQuery(text: "", filters: filters),
            limit: 10
        )
        XCTAssertEqual(results.map { $0.previewText }, ["image"])
    }

    func testDateFilter() {
        let now = Date(timeIntervalSince1970: 100_000)
        let items = [item("recent", capturedAt: 99_000), item("old", capturedAt: 10_000)]
        var filters = SearchFilters()
        filters.dateRange = .lastHour

        let results = SearchMatcher.search(
            items,
            query: SearchQuery(text: "", filters: filters),
            now: now,
            limit: 10
        )
        XCTAssertEqual(results.map { $0.previewText }, ["recent"])
    }

    func testCategoryFilter() {
        let emailItem = ClipboardItem(
            primaryType: .text,
            previewText: "mail",
            capturedAt: Date(timeIntervalSince1970: 0),
            contentFingerprint: "fp-email",
            representations: [],
            categoryKey: "email"
        )
        let plainItem = item("plain")

        var filters = SearchFilters()
        filters.categoryKeys = ["email"]

        let results = SearchMatcher.search(
            [emailItem, plainItem],
            query: SearchQuery(text: "", filters: filters),
            limit: 10
        )
        XCTAssertEqual(results.map { $0.previewText }, ["mail"])
    }

    func testApplicationFilter() {
        let items = [
            item("a", bundleIdentifier: "com.a"),
            item("b", bundleIdentifier: "com.b")
        ]
        var filters = SearchFilters()
        filters.applicationIdentifiers = ["com.a"]

        let results = SearchMatcher.search(
            items,
            query: SearchQuery(text: "", filters: filters),
            limit: 10
        )
        XCTAssertEqual(results.map { $0.previewText }, ["a"])
    }

    func testDateRangeBounds() {
        let now = Date(timeIntervalSince1970: 100_000)
        let bounds = SearchDateRange.lastDay.bounds(now: now)

        XCTAssertEqual(bounds.to, now)
        XCTAssertEqual(bounds.from, now.addingTimeInterval(-86_400))
        XCTAssertTrue(SearchDateRange.lastHour.contains(now.addingTimeInterval(-10), now: now))
        XCTAssertFalse(SearchDateRange.lastHour.contains(now.addingTimeInterval(-4_000), now: now))
    }

    func testNilPreviewNeverMatchesText() {
        XCTAssertNil(SearchMatcher.score(for: item(nil), query: "anything"))
        XCTAssertEqual(SearchMatcher.search([item(nil)], query: SearchQuery(text: ""), limit: 10).count, 1)
    }
}
