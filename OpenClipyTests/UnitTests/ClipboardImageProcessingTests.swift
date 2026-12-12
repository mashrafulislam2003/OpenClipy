import CoreGraphics
import ImageIO
import XCTest
@testable import OpenClipy

enum TestImageFactory {
    static func png(width: Int, height: Int) -> Data? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        guard let image = context.makeImage() else {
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

        return output as Data
    }
}

final class ClipboardImageProcessingTests: XCTestCase {
    private let pngMagic = Data([0x89, 0x50, 0x4E, 0x47])

    func testInspectReadsPixelDimensions() throws {
        let data = try XCTUnwrap(TestImageFactory.png(width: 40, height: 20))
        XCTAssertEqual(ImageInspector.inspect(data), ImageInfo(pixelWidth: 40, pixelHeight: 20))
    }

    func testThumbnailIsBoundedAndEncodedAsPNG() throws {
        let data = try XCTUnwrap(TestImageFactory.png(width: 400, height: 200))
        let thumbnail = try XCTUnwrap(ThumbnailGenerator.makeThumbnail(from: data, maxPixelSize: 32))

        XCTAssertLessThanOrEqual(thumbnail.pixelWidth, 32)
        XCTAssertLessThanOrEqual(thumbnail.pixelHeight, 32)
        XCTAssertFalse(thumbnail.pngData.isEmpty)
        XCTAssertEqual(thumbnail.pngData.prefix(4), pngMagic)
    }

    func testThumbnailDoesNotUpscaleSmallImages() throws {
        let data = try XCTUnwrap(TestImageFactory.png(width: 10, height: 10))
        let thumbnail = try XCTUnwrap(ThumbnailGenerator.makeThumbnail(from: data, maxPixelSize: 64))

        XCTAssertEqual(thumbnail.pixelWidth, 10)
        XCTAssertEqual(thumbnail.pixelHeight, 10)
    }

    func testCorruptImageDataIsRejected() {
        XCTAssertNil(ImageInspector.inspect(Data([0x00, 0x01, 0x02])))
        XCTAssertNil(ThumbnailGenerator.makeThumbnail(from: Data("nope".utf8)))
    }
}
