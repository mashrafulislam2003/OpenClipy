import CoreGraphics
import ImageIO
import XCTest
@testable import OpenClipy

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
