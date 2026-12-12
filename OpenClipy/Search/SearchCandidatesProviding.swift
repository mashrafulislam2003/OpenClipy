import Foundation

protocol SearchCandidatesProviding: AnyObject {
    func fetchCandidates(filters: SearchFilters) throws -> [ClipboardItem]
}
