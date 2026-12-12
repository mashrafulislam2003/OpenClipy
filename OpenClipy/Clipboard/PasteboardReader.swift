import AppKit

protocol ClipboardSourceProviding {
    func currentSource() -> ClipboardSource
}

struct FrontmostApplicationSourceProvider: ClipboardSourceProviding {
    func currentSource() -> ClipboardSource {
        guard let application = NSWorkspace.shared.frontmostApplication else {
            return .unknown
        }

        return ClipboardSource(
            bundleIdentifier: application.bundleIdentifier,
            applicationName: application.localizedName
        )
    }
}

final class GeneralPasteboardReader: ClipboardReading {
    private let pasteboard: NSPasteboard
    private let sourceProvider: ClipboardSourceProviding

    init(
        pasteboard: NSPasteboard = .general,
        sourceProvider: ClipboardSourceProviding = FrontmostApplicationSourceProvider()
    ) {
        self.pasteboard = pasteboard
        self.sourceProvider = sourceProvider
    }

    func currentChangeCount() -> Int {
        pasteboard.changeCount
    }

    func readItem() throws -> ClipboardSnapshotItem? {
        guard let items = pasteboard.pasteboardItems, !items.isEmpty else {
            return nil
        }

        var representations: [ClipboardSnapshotRepresentation] = []
        var seenTypes = Set<String>()

        for item in items {
            for type in item.types {
                let identifier = type.rawValue
                guard !seenTypes.contains(identifier) else {
                    continue
                }
                guard let data = item.data(forType: type), !data.isEmpty else {
                    continue
                }

                seenTypes.insert(identifier)
                representations.append(
                    ClipboardSnapshotRepresentation(pasteboardType: identifier, data: data)
                )
            }
        }

        guard !representations.isEmpty else {
            return nil
        }

        representations.sort { $0.pasteboardType < $1.pasteboardType }
        return ClipboardSnapshotItem(
            representations: representations,
            source: sourceProvider.currentSource()
        )
    }
}
