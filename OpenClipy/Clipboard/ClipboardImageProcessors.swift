import CoreGraphics
import Foundation
import ImageIO

struct ImageInfo: Equatable {
    let pixelWidth: Int
    let pixelHeight: Int
}

enum ImageInspector {
    static func inspect(_ data: Data) -> ImageInfo? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as NSDictionary? else {
            return nil
        }
        guard let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0,
              height > 0 else {
            return nil
        }

        return ImageInfo(pixelWidth: width, pixelHeight: height)
    }
}

enum ThumbnailGenerator {
    static let defaultMaxPixelSize = 160

    static func makeThumbnail(
        from data: Data,
        maxPixelSize: Int = defaultMaxPixelSize
    ) -> ClipboardThumbnail? {
        guard maxPixelSize > 0,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            "public.png" as CFString,
            1,
            nil
        ) else {
            return nil
        }

        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }

        return ClipboardThumbnail(
            pngData: output as Data,
            pixelWidth: image.width,
            pixelHeight: image.height
        )
    }
}
