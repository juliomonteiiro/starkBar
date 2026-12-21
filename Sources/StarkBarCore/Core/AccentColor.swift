import Foundation

struct AccentColor: Codable, Equatable, Hashable, Sendable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(redComponent: Double, greenComponent: Double, blueComponent: Double) {
        self.init(
            red: Self.byte(redComponent),
            green: Self.byte(greenComponent),
            blue: Self.byte(blueComponent)
        )
    }

    init?(hex text: String) {
        var digits = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if digits.hasPrefix("#") {
            digits.removeFirst()
        }
        guard digits.utf8.count == 6, digits.utf8.allSatisfy(\.isASCIIHexDigit), let value = UInt32(digits, radix: 16) else {
            return nil
        }
        self.init(
            red: UInt8((value >> 16) & 0xFF),
            green: UInt8((value >> 8) & 0xFF),
            blue: UInt8(value & 0xFF)
        )
    }

    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let color = AccentColor(hex: text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Cor hexadecimal inválida."))
        }
        self = color
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(hex)
    }

    var hex: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    var redComponent: Double { Double(red) / 255 }
    var greenComponent: Double { Double(green) / 255 }
    var blueComponent: Double { Double(blue) / 255 }

    private static func byte(_ component: Double) -> UInt8 {
        guard component.isFinite else {
            return 0
        }
        return UInt8((min(max(component, 0), 1) * 255).rounded())
    }
}

private extension UInt8 {
    var isASCIIHexDigit: Bool {
        (0x30...0x39).contains(self) || (0x41...0x46).contains(self) || (0x61...0x66).contains(self)
    }
}
