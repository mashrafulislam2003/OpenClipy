import XCTest
@testable import OpenClipy

private final class FakeSearchCandidates: SearchCandidatesProviding {
    var items: [ClipboardItem] = []
    var error: AppError?
    private(set) var receivedFilters: [SearchFilters] = []

    func fetchCandidates(filters: SearchFilters) throws -> [ClipboardItem] {
        receivedFilters.append(filters)
        if let error = error {
            throw error
        }
        return items
    }
}

final class ClipboardSearchServiceTests: XCTestCase {
    private var store: FakeSearchCandidates!
    private var service: ClipboardSearchService!

    private func item(_ preview: String, capturedAt: TimeInterval = 1_000) -> ClipboardItem {
        ClipboardItem(
            primaryType: .text,
            previewText: preview,
            capturedAt: Date(timeIntervalSince1970: capturedAt),
            contentFingerprint: "fp-\(preview)",
            representations: []
        )
    }

    override func setUp() {
        super.setUp()
        store = FakeSearchCandidates()
        service = ClipboardSearchService(store: store)
    }

    func testSearchAppliesTextMatchingToCandidates() throws {
        store.items = [item("alpha"), item("beta")]

        let results = try service.search(SearchQuery(text: "alp"), limit: 10)

        XCTAssertEqual(results.map { $0.previewText }, ["alpha"])
    }

    func testFiltersAreForwardedToStore() throws {
        var filters = SearchFilters()
        filters.tagNames = ["Work"]
        filters.collectionIDs = [UUID()]
        store.items = [item("alpha")]

        _ = try service.search(SearchQuery(text: "", filters: filters), limit: 10)

        XCTAssertEqual(store.receivedFilters.count, 1)
        XCTAssertEqual(store.receivedFilters.first?.tagNames, ["Work"])
        XCTAssertEqual(store.receivedFilters.first?.collectionIDs, filters.collectionIDs)
    }

    func testLocalFiltersStillApply() throws {
        store.items = [item("image entry")].map { entry in
            ClipboardItem(
                id: entry.id,
                primaryType: .image,
                previewText: entry.previewText,
                capturedAt: entry.capturedAt,
                contentFingerprint: entry.contentFingerprint,
                representations: []
            )
        }
        var filters = SearchFilters()
        filters.contentTypes = [.text]

        let results = try service.search(SearchQuery(text: "", filters: filters), limit: 10)
        XCTAssertTrue(results.isEmpty)
    }

    func testLimitAndZeroLimit() throws {
        store.items = [item("a"), item("b"), item("c")]

        XCTAssertEqual(try service.search(SearchQuery(text: ""), limit: 2).count, 2)
        XCTAssertTrue(try service.search(SearchQuery(text: ""), limit: 0).isEmpty)
    }

    func testStoreErrorPropagates() {
        store.error = .storageFailure(operation: "test")

        XCTAssertThrowsError(try service.search(SearchQuery(text: ""), limit: 10))
    }

    func testCompletionAPI() {
        store.items = [item("alpha")]
        let expectation = expectation(description: "search delivered")
        var delivered: Result<[ClipboardItem], AppError>?

        service.search(SearchQuery(text: "alp"), limit: 10) { result in
            delivered = result
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 2)
        XCTAssertEqual(try? delivered?.get().first?.previewText, "alpha")
    }
}
