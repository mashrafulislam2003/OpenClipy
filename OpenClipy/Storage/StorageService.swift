import Foundation

protocol AttachmentStoring: AnyObject {
    func store(
        data: Data,
        fileExtension: String?,
        completion: @escaping (Result<String, AppError>) -> Void
    )
    func load(relativePath: String, completion: @escaping (Result<Data, AppError>) -> Void)
    func remove(relativePath: String, completion: @escaping (Result<Void, AppError>) -> Void)
}

protocol SynchronousAttachmentStoring {
    func store(data: Data, fileExtension: String?) throws -> String
    func load(relativePath: String) throws -> Data
    func remove(relativePath: String) throws
}

protocol StorageLocating {
    var location: ApplicationStorageLocation { get }
}
