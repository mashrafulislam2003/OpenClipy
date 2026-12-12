import Foundation

struct AppConfiguration: Equatable {
    let info: AppInfo
    let bundleIdentifier: String
    let storageLocation: ApplicationStorageLocation
    let retentionPolicy: RetentionPolicy

    init(
        info: AppInfo,
        bundleIdentifier: String,
        storageLocation: ApplicationStorageLocation,
        retentionPolicy: RetentionPolicy = .default
    ) {
        self.info = info
        self.bundleIdentifier = bundleIdentifier
        self.storageLocation = storageLocation
        self.retentionPolicy = retentionPolicy
    }

    static func live(
        bundle: Bundle = .main,
        fileManager: FileManager = .default
    ) throws -> AppConfiguration {
        let info = AppInfo.mainBundle(bundle)

        guard let bundleIdentifier = bundle.bundleIdentifier, !bundleIdentifier.isEmpty else {
            throw AppError.configurationFailure(missingKey: "CFBundleIdentifier")
        }

        let storageLocation = try ApplicationStorageLocation.applicationSupport(
            applicationIdentifier: bundleIdentifier,
            fileManager: fileManager
        )

        return AppConfiguration(
            info: info,
            bundleIdentifier: bundleIdentifier,
            storageLocation: storageLocation,
            retentionPolicy: .default
        )
    }
}
