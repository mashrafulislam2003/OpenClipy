import Foundation

enum AppError: Error, Equatable {
    case storageFailure(operation: String)
    case clipboardFailure(operation: String)
    case configurationFailure(missingKey: String)
    case permissionDenied(permission: String)
    case featureUnavailable(feature: String)
}

extension AppError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .storageFailure(let operation):
            return "A storage operation failed: \(operation)."
        case .clipboardFailure(let operation):
            return "A clipboard operation failed: \(operation)."
        case .configurationFailure(let missingKey):
            return "A required configuration value is missing: \(missingKey)."
        case .permissionDenied(let permission):
            return "Permission denied: \(permission)."
        case .featureUnavailable(let feature):
            return "Feature unavailable: \(feature)."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .storageFailure:
            return "Check available disk space and file permissions, then try again."
        case .clipboardFailure:
            return "Try copying the content again."
        case .configurationFailure:
            return "Reinstall the application or report the missing value."
        case .permissionDenied:
            return "Grant access in System Settings and try again."
        case .featureUnavailable:
            return "This feature is not available in the current build."
        }
    }
}

extension AppError: CustomStringConvertible {
    var description: String {
        errorDescription ?? "Unknown error."
    }
}
