import AppKit
import Foundation

extension ColorInfo {
    var rgbString: String {
        let components = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return "rgb(\(components[0]), \(components[1]), \(components[2]))"
    }

    var hslComponents: (hue: Double, saturation: Double, lightness: Double) {
        let maximum = max(red, green, blue)
        let minimum = min(red, green, blue)
        let delta = maximum - minimum

        var hue: Double = 0
        if delta > 0 {
            if maximum == red {
                hue = ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
            } else if maximum == green {
                hue = (blue - red) / delta + 2
            } else {
                hue = (red - green) / delta + 4
            }
            hue *= 60
            if hue < 0 {
                hue += 360
            }
        }

        let lightness = (maximum + minimum) / 2
        let saturation = delta == 0
            ? 0
            : delta / (1 - abs(2 * lightness - 1))

        return (hue, saturation, lightness)
    }

    var hslString: String {
        let hsl = hslComponents
        let hue = Int(hsl.hue.rounded())
        let saturation = Int((hsl.saturation * 100).rounded())
        let lightness = Int((hsl.lightness * 100).rounded())
        return "hsl(\(hue), \(saturation)%, \(lightness)%)"
    }

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha))
    }
}

enum ColorSwatchRenderer {
    static func image(for info: ColorInfo, size: NSSize = NSSize(width: 80, height: 80)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        info.nsColor.setFill()
        NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 6, yRadius: 6).fill()
        image.unlockFocus()
        return image
    }
}
