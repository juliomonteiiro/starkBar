import Foundation

enum BarMode: String, Codable, CaseIterable, Sendable {
    case todos
    case limitar
}

enum BarCriterion: String, Codable, CaseIterable, Sendable {
    case urgencia
    case ordemFixa
    case recente
}

enum IdleStyle: String, Codable, CaseIterable, Sendable {
    case esmaecidos
    case ocultos
}

struct BarPreferences: Codable, Equatable, Sendable {
    enum Defaults {
        static let mode = BarMode.todos
        static let limit = 4
        static let criterion = BarCriterion.urgencia
        static let pinned: Set<MascotKind> = []
        static let idleStyle = IdleStyle.esmaecidos
        static let effectsIntensityPercent = 100
    }

    enum Limits {
        static let limit: ClosedRange<Int> = 1...8
        static let effectsIntensityPercent: ClosedRange<Int> = 0...100
    }

    var mode: BarMode
    var limit: Int
    var criterion: BarCriterion
    var pinned: Set<MascotKind>
    var idleStyle: IdleStyle
    var effectsIntensityPercent: Int

    init(
        mode: BarMode = Defaults.mode,
        limit: Int = Defaults.limit,
        criterion: BarCriterion = Defaults.criterion,
        pinned: Set<MascotKind> = Defaults.pinned,
        idleStyle: IdleStyle = Defaults.idleStyle,
        effectsIntensityPercent: Int = Defaults.effectsIntensityPercent
    ) {
        self.mode = mode
        self.limit = limit
        self.criterion = criterion
        self.pinned = pinned
        self.idleStyle = idleStyle
        self.effectsIntensityPercent = effectsIntensityPercent
    }

    private enum CodingKeys: String, CodingKey {
        case mode
        case limit
        case criterion
        case pinned
        case idleStyle
        case effectsIntensityPercent
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let pinnedNames = container.decodeTolerantly([String].self, forKey: .pinned) ?? []
        self.init(
            mode: container.decodeTolerantly(String.self, forKey: .mode).flatMap(BarMode.init(rawValue:)) ?? Defaults.mode,
            limit: container.decodeTolerantly(Int.self, forKey: .limit) ?? Defaults.limit,
            criterion: container.decodeTolerantly(String.self, forKey: .criterion).flatMap(BarCriterion.init(rawValue:)) ?? Defaults.criterion,
            pinned: Set(pinnedNames.compactMap(MascotKind.init(rawValue:))),
            idleStyle: container.decodeTolerantly(String.self, forKey: .idleStyle).flatMap(IdleStyle.init(rawValue:)) ?? Defaults.idleStyle,
            effectsIntensityPercent: container.decodeTolerantly(Int.self, forKey: .effectsIntensityPercent) ?? Defaults.effectsIntensityPercent
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(mode, forKey: .mode)
        try container.encode(limit, forKey: .limit)
        try container.encode(criterion, forKey: .criterion)
        try container.encode(pinned.map(\.rawValue).sorted(), forKey: .pinned)
        try container.encode(idleStyle, forKey: .idleStyle)
        try container.encode(effectsIntensityPercent, forKey: .effectsIntensityPercent)
    }

    var effectsIntensity: Double {
        Double(effectsIntensityPercent) / 100
    }

    var effectiveLimit: Int? {
        mode == .limitar ? limit : nil
    }

    func sanitized() -> BarPreferences {
        var result = self
        result.limit = PreferencesValidation.clamp(limit, to: Limits.limit)
        result.effectsIntensityPercent = PreferencesValidation.clamp(effectsIntensityPercent, to: Limits.effectsIntensityPercent)
        return result
    }
}
