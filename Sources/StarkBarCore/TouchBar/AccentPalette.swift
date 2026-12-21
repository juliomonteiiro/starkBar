import Foundation

enum AccentPalette {
    static let chromaticSaturation: ClosedRange<Double> = 0.55...0.92
    static let achromaticThreshold = 0.08
    static let coreLuminanceFloor = 0.30
    static let ringLuminanceFloor = 0.22
    static let highlightLuminanceFloor = 0.55
    private static let ringValue = 0.92
    private static let ringSaturationBoost = 0.05
    private static let highlightSaturationRatio = 0.45
    private static let glowSaturationRatio = 0.97
    private static let saturationStep = 0.02

    private static let cache = Cache()

    static func palette(for accent: AccentColor) -> MascotPalette {
        cache.palette(for: accent) { make(from: accent) }
    }

    static func luminance(_ color: PaletteColor) -> Double {
        func linear(_ component: CGFloat) -> Double {
            let value = Double(component)
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    private static func make(from accent: AccentColor) -> MascotPalette {
        let source = hsv(accent)
        let isChromatic = source.saturation >= achromaticThreshold
        let saturation = isChromatic
            ? PreferencesValidation.clamp(source.saturation, to: chromaticSaturation)
            : source.saturation
        let hue = source.hue

        return MascotPalette(
            core: visible(hue: hue, saturation: saturation, value: 1, floor: coreLuminanceFloor),
            ring: visible(
                hue: hue, saturation: min(saturation + ringSaturationBoost, 1), value: ringValue, floor: ringLuminanceFloor
            ),
            highlight: visible(
                hue: hue, saturation: saturation * highlightSaturationRatio, value: 1, floor: highlightLuminanceFloor
            ),
            glow: visible(hue: hue, saturation: saturation * glowSaturationRatio, value: 1, floor: coreLuminanceFloor)
        )
    }

    private static func visible(hue: Double, saturation: Double, value: Double, floor: Double) -> PaletteColor {
        var current = saturation
        var color = rgb(hue: hue, saturation: current, value: value)
        while luminance(color) < floor && current > 0 {
            current = max(0, current - saturationStep)
            color = rgb(hue: hue, saturation: current, value: value)
        }
        return color
    }

    private struct HSV {
        var hue: Double
        var saturation: Double
        var value: Double
    }

    private static func hsv(_ accent: AccentColor) -> HSV {
        let red = accent.redComponent
        let green = accent.greenComponent
        let blue = accent.blueComponent
        let maximum = max(red, green, blue)
        let delta = maximum - min(red, green, blue)
        guard delta > 0 else {
            return HSV(hue: 0, saturation: 0, value: maximum)
        }
        let sector: Double
        switch maximum {
        case red:
            sector = ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
        case green:
            sector = (blue - red) / delta + 2
        default:
            sector = (red - green) / delta + 4
        }
        let hue = (sector < 0 ? sector + 6 : sector) / 6
        return HSV(hue: hue, saturation: delta / maximum, value: maximum)
    }

    private static func rgb(hue: Double, saturation: Double, value: Double) -> PaletteColor {
        let scaled = (hue - hue.rounded(.down)) * 6
        let sector = Int(scaled)
        let fraction = scaled - Double(sector)
        let low = value * (1 - saturation)
        let falling = value * (1 - saturation * fraction)
        let rising = value * (1 - saturation * (1 - fraction))
        let channels: (Double, Double, Double)
        switch sector {
        case 0:
            channels = (value, rising, low)
        case 1:
            channels = (falling, value, low)
        case 2:
            channels = (low, value, rising)
        case 3:
            channels = (low, falling, value)
        case 4:
            channels = (rising, low, value)
        default:
            channels = (value, low, falling)
        }
        return PaletteColor(CGFloat(channels.0), CGFloat(channels.1), CGFloat(channels.2))
    }

    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var palettes: [AccentColor: MascotPalette] = [:]

        func palette(for accent: AccentColor, make: () -> MascotPalette) -> MascotPalette {
            lock.lock()
            defer { lock.unlock() }
            if let cached = palettes[accent] {
                return cached
            }
            let created = make()
            palettes[accent] = created
            return created
        }
    }
}
