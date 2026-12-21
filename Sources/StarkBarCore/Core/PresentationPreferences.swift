import Foundation

enum PresentationSurface: String, Codable, CaseIterable, Sendable {
    case touchBar
    case hudFlutuante
    case barraDeMenus
    case automatico

    func resolved(hasTouchBar: Bool) -> PresentationSurface {
        guard self == .automatico else {
            return self
        }
        return hasTouchBar ? .touchBar : .hudFlutuante
    }
}

enum HUDPosition: String, Codable, CaseIterable, Sendable {
    case topLeft
    case topCenter
    case topRight
    case bottomLeft
    case bottomCenter
    case bottomRight
}

enum HUDSize: String, Codable, CaseIterable, Sendable {
    case small
    case medium
    case large

    var scale: Double {
        switch self {
        case .small:
            return 0.8
        case .medium:
            return 1.0
        case .large:
            return 1.25
        }
    }
}

struct HUDOrigin: Codable, Equatable, Sendable {
    static let limit: Double = 1_000_000

    var x: Double
    var y: Double

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    init(_ point: CGPoint) {
        self.init(x: Double(point.x), y: Double(point.y))
    }

    var point: CGPoint {
        CGPoint(x: x, y: y)
    }

    var isValid: Bool {
        x.isFinite && y.isFinite && abs(x) <= Self.limit && abs(y) <= Self.limit
    }
}

struct PresentationPreferences: Codable, Equatable, Sendable {
    enum Defaults {
        static let surface = PresentationSurface.automatico
        static let hudPosition = HUDPosition.bottomCenter
        static let hudSize = HUDSize.medium
        static let hudHidden = false
        static let hudOrigin: HUDOrigin? = nil
    }

    var surface: PresentationSurface
    var hudPosition: HUDPosition
    var hudSize: HUDSize
    var hudHidden: Bool
    var hudOrigin: HUDOrigin?

    init(
        surface: PresentationSurface = Defaults.surface,
        hudPosition: HUDPosition = Defaults.hudPosition,
        hudSize: HUDSize = Defaults.hudSize,
        hudHidden: Bool = Defaults.hudHidden,
        hudOrigin: HUDOrigin? = Defaults.hudOrigin
    ) {
        self.surface = surface
        self.hudPosition = hudPosition
        self.hudSize = hudSize
        self.hudHidden = hudHidden
        self.hudOrigin = hudOrigin
    }

    private enum CodingKeys: String, CodingKey {
        case surface
        case hudPosition
        case hudSize
        case hudHidden
        case hudOrigin
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            surface: container.decodeTolerantly(String.self, forKey: .surface).flatMap(PresentationSurface.init(rawValue:)) ?? Defaults.surface,
            hudPosition: container.decodeTolerantly(String.self, forKey: .hudPosition).flatMap(HUDPosition.init(rawValue:)) ?? Defaults.hudPosition,
            hudSize: container.decodeTolerantly(String.self, forKey: .hudSize).flatMap(HUDSize.init(rawValue:)) ?? Defaults.hudSize,
            hudHidden: container.decodeTolerantly(Bool.self, forKey: .hudHidden) ?? Defaults.hudHidden,
            hudOrigin: container.decodeTolerantly(HUDOrigin.self, forKey: .hudOrigin).flatMap { $0.isValid ? $0 : nil }
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(surface, forKey: .surface)
        try container.encode(hudPosition, forKey: .hudPosition)
        try container.encode(hudSize, forKey: .hudSize)
        try container.encode(hudHidden, forKey: .hudHidden)
        try container.encodeIfPresent(hudOrigin, forKey: .hudOrigin)
    }

    func sanitized() -> PresentationPreferences {
        var result = self
        if let origin = hudOrigin, !origin.isValid {
            result.hudOrigin = nil
        }
        return result
    }
}
