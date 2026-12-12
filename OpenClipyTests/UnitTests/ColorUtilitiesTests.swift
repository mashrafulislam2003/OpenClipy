import AppKit
import XCTest
@testable import OpenClipy

final class ColorUtilitiesTests: XCTestCase {
    private let red = ColorInfo(red: 1, green: 0, blue: 0, alpha: 1)
    private let green = ColorInfo(red: 0, green: 1, blue: 0, alpha: 1)
    private let gray = ColorInfo(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)

    func testHexValues() {
        XCTAssertEqual(red.hexString, "#ff0000")
        XCTAssertEqual(green.hexString, "#00ff00")
        XCTAssertEqual(ColorInfo(red: 0, green: 0, blue: 0, alpha: 1).hexString, "#000000")
    }

    func testRGBValues() {
        XCTAssertEqual(red.rgbString, "rgb(255, 0, 0)")
        XCTAssertEqual(gray.rgbString, "rgb(128, 128, 128)")
    }

    func testHSLValues() {
        XCTAssertEqual(red.hslString, "hsl(0, 100%, 50%)")
        XCTAssertEqual(green.hslString, "hsl(120, 100%, 50%)")
        XCTAssertEqual(gray.hslString, "hsl(0, 0%, 50%)")
    }

    func testHSLComponentsForBlue() {
        let blue = ColorInfo(red: 0, green: 0, blue: 1, alpha: 1)
        let hsl = blue.hslComponents

        XCTAssertEqual(hsl.hue, 240, accuracy: 0.5)
        XCTAssertEqual(hsl.saturation, 1, accuracy: 0.01)
        XCTAssertEqual(hsl.lightness, 0.5, accuracy: 0.01)
    }

    func testSwatchRendering() {
        let image = ColorSwatchRenderer.image(for: red, size: NSSize(width: 40, height: 40))

        XCTAssertEqual(image.size, NSSize(width: 40, height: 40))
        XCTAssertNotNil(image.tiffRepresentation)
    }

    func testNSColorConversion() {
        let color = red.nsColor.usingColorSpace(.sRGB)

        XCTAssertEqual(Double(color?.redComponent ?? 0), 1, accuracy: 0.01)
        XCTAssertEqual(Double(color?.greenComponent ?? 1), 0, accuracy: 0.01)
        XCTAssertEqual(Double(color?.blueComponent ?? 1), 0, accuracy: 0.01)
    }
}
