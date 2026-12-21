import Foundation

struct AppearancePreferences: Codable, Equatable, Sendable {
    enum Defaults {
        static let glowIntensity = 1.0
        static let hologramScale = 1.0
        static let agentOrder: [MascotKind] = MascotKind.allCases
    }

    enum Limits {
        static let glowIntensity: ClosedRange<Double> = 0.5...1.5
        static let hologramScale: ClosedRange<Double> = 0.8...1.0
    }

    var glowIntensity: Double
    var hologramScale: Double
    var agentOrder: [MascotKind] {
        didSet {
            let valid = Self.validOrder(agentOrder)
            if valid != agentOrder {
                agentOrder = valid
            }
        }
    }

    init(
        glowIntensity: Double = Defaults.glowIntensity,
        hologramScale: Double = Defaults.hologramScale,
        agentOrder: [MascotKind] = Defaults.agentOrder
    ) {
        self.glowIntensity = glowIntensity
        self.hologramScale = hologramScale
        self.agentOrder = Self.validOrder(agentOrder)
    }

    private enum CodingKeys: String, CodingKey {
        case glowIntensity
        case hologramScale
        case agentOrder
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let names = try container.decodeIfPresent([String].self, forKey: .agentOrder) ?? []
        self.init(
            glowIntensity: try container.decodeIfPresent(Double.self, forKey: .glowIntensity) ?? Defaults.glowIntensity,
            hologramScale: try container.decodeIfPresent(Double.self, forKey: .hologramScale) ?? Defaults.hologramScale,
            agentOrder: names.compactMap(MascotKind.init(rawValue:))
        )
    }

    static func validOrder(_ order: [MascotKind]) -> [MascotKind] {
        var seen = Set<MascotKind>()
        let unique = order.filter { seen.insert($0).inserted }
        return unique + MascotKind.allCases.filter { !seen.contains($0) }
    }

    func sanitized() -> AppearancePreferences {
        AppearancePreferences(
            glowIntensity: PreferencesValidation.clamp(
                glowIntensity, to: Limits.glowIntensity, nonFiniteFallback: Defaults.glowIntensity
            ),
            hologramScale: PreferencesValidation.clamp(
                hologramScale, to: Limits.hologramScale, nonFiniteFallback: Defaults.hologramScale
            ),
            agentOrder: agentOrder
        )
    }
}
