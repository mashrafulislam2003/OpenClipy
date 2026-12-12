import Foundation

struct ClipboardCollection: Equatable, Hashable {
    let id: UUID
    let name: String
    let createdAt: Date
    let sortOrder: Int
}

struct ClipboardTag: Equatable, Hashable {
    let id: UUID
    let name: String
    let normalizedName: String
    let colorToken: String?
}
