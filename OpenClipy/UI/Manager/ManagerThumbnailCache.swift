import AppKit

final class ManagerThumbnailCache {
    private let attachments: SynchronousAttachmentStoring
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var cache: [UUID: NSImage] = [:]
    private var order: [UUID] = []
    private let capacity: Int

    init(
        attachments: SynchronousAttachmentStoring,
        capacity: Int = 120,
        queue: DispatchQueue = DispatchQueue(
            label: "org.openclipy.manager.thumbnails",
            qos: .utility
        )
    ) {
        self.attachments = attachments
        self.capacity = max(1, capacity)
        self.queue = queue
    }

    func cachedImage(for id: UUID) -> NSImage? {
        lock.lock()
        defer { lock.unlock() }
        return cache[id]
    }

    func image(for item: ClipboardItem, completion: @escaping (UUID, NSImage?) -> Void) {
        if let cached = cachedImage(for: item.id) {
            completion(item.id, cached)
            return
        }

        guard let path = imagePath(for: item) else {
            completion(item.id, nil)
            return
        }

        queue.async { [weak self] in
            guard let self = self else {
                return
            }

            var image: NSImage?
            if let data = try? self.attachments.load(relativePath: path),
               let thumbnail = ThumbnailGenerator.makeThumbnail(from: data, maxPixelSize: 160) {
                image = NSImage(data: thumbnail.pngData)
            }

            if let image = image {
                self.store(image, for: item.id)
            }

            DispatchQueue.main.async {
                completion(item.id, image)
            }
        }
    }

    private func store(_ image: NSImage, for id: UUID) {
        lock.lock()
        defer { lock.unlock() }

        if cache[id] == nil {
            order.append(id)
        }
        cache[id] = image

        while order.count > capacity {
            let evicted = order.removeFirst()
            cache[evicted] = nil
        }
    }

    private func imagePath(for item: ClipboardItem) -> String? {
        item.representations.first { representation in
            guard representation.attachmentRelativePath != nil else {
                return false
            }
            return representation.pasteboardType == ClipboardTypeDetector.pngType
                || representation.pasteboardType == ClipboardTypeDetector.tiffType
        }?.attachmentRelativePath
    }
}
