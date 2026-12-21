import AppKit

struct PaletteColor: Hashable, Sendable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat

    init(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    func cgColor(alpha: CGFloat = 1) -> CGColor {
        Self.cache.color(self, alpha: alpha)
    }

    private static let cache = CGColorCache()
}

private final class CGColorCache: @unchecked Sendable {
    private struct Key: Hashable {
        var color: PaletteColor
        var alpha: CGFloat
    }

    private let lock = NSLock()
    private var colors: [Key: CGColor] = [:]

    func color(_ color: PaletteColor, alpha: CGFloat) -> CGColor {
        lock.lock()
        defer { lock.unlock() }
        let key = Key(color: color, alpha: alpha)
        if let cached = colors[key] {
            return cached
        }
        let created = CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: alpha)
        colors[key] = created
        return created
    }
}

struct MascotPalette: Sendable {
    let core: PaletteColor
    let ring: PaletteColor
    let highlight: PaletteColor
    let glow: PaletteColor

    static let nucleusWhite = PaletteColor(1.000, 0.974, 0.903)
    static let sparkWhite = PaletteColor(1.000, 0.983, 0.936)
    static let markWhite = PaletteColor(0.976, 0.999, 0.984)
    static let glitchRed = PaletteColor(1.000, 0.300, 0.232)
    static let glitchAmber = PaletteColor(1.000, 0.731, 0.178)
    static let satelliteWhite = PaletteColor(1.000, 0.999, 0.968)
    static let mindStone = PaletteColor(1.000, 0.780, 0.280)

    static func satellite(for mascot: MascotKind) -> NSColor {
        satelliteColor(for: mascot).nsColor
    }

    static func satelliteColor(for mascot: MascotKind) -> PaletteColor {
        AgentCatalog.definition(for: mascot).palette.satellite
    }

    private enum Look: Hashable {
        case active
        case waiting
        case completed
        case error
        case inactive
    }

    private struct Key: Hashable {
        var look: Look
        var mascot: MascotKind
    }

    private static let table: [Key: MascotPalette] = {
        var result: [Key: MascotPalette] = [:]
        for definition in AgentCatalog.agents {
            result[Key(look: .active, mascot: definition.mascot)] = definition.palette.active
            result[Key(look: .waiting, mascot: definition.mascot)] = definition.palette.waiting
        }
        let shared: [(Look, MascotPalette)] = [
            (.completed, MascotPalette(
                core: PaletteColor(0.237, 0.905, 0.628),
                ring: PaletteColor(0.137, 0.723, 0.515),
                highlight: PaletteColor(0.798, 0.993, 0.887),
                glow: PaletteColor(0.288, 0.937, 0.664)
            )),
            (.error, MascotPalette(
                core: PaletteColor(1.000, 0.359, 0.304),
                ring: PaletteColor(0.880, 0.249, 0.208),
                highlight: PaletteColor(1.000, 0.689, 0.645),
                glow: PaletteColor(1.000, 0.358, 0.280)
            )),
            (.inactive, MascotPalette(
                core: PaletteColor(0.686, 0.494, 0.234),
                ring: PaletteColor(0.478, 0.350, 0.158),
                highlight: PaletteColor(0.790, 0.625, 0.349),
                glow: PaletteColor(0.557, 0.393, 0.158)
            ))
        ]
        for (look, palette) in shared {
            for mascot in MascotKind.allCases {
                result[Key(look: look, mascot: mascot)] = palette
            }
        }
        return result
    }()

    private static func look(for state: AssistantState) -> Look {
        switch state {
        case .completed:
            return .completed
        case .error:
            return .error
        case .inactive:
            return .inactive
        case .waiting:
            return .waiting
        case .idle, .thinking, .working:
            return .active
        }
    }

    static func palette(for state: AssistantState, mascot: MascotKind) -> MascotPalette {
        guard let palette = table[Key(look: look(for: state), mascot: mascot)] else {
            preconditionFailure("Paleta ausente para \(state) e \(mascot)")
        }
        return palette
    }

    static func palette(for state: AssistantState, mascot: MascotKind, accent: AccentColor?) -> MascotPalette {
        guard let accent, look(for: state) == .active else {
            return palette(for: state, mascot: mascot)
        }
        return AccentPalette.palette(for: accent)
    }
}
