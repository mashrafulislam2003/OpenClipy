import Foundation

struct AppInfo: Equatable {
    let name: String
    let version: String
    let build: String

    var versionDescription: String {
        "Version \(version) (\(build))"
    }

    static func mainBundle(_ bundle: Bundle = .main) -> AppInfo {
        let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "OpenClipy"
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return AppInfo(name: name, version: version, build: build)
    }
}
