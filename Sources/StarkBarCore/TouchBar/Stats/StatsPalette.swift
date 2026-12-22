import AppKit

struct StatsColors: Equatable, Sendable {
    let core: PaletteColor
    let ring: PaletteColor
    let highlight: PaletteColor
    let glow: PaletteColor
}

enum StatsPalette {
    static let calm = StatsColors(
        core: PaletteColor(0.331, 0.789, 1.000),
        ring: PaletteColor(0.193, 0.604, 0.961),
        highlight: PaletteColor(0.851, 0.960, 1.000),
        glow: PaletteColor(0.398, 0.822, 1.000)
    )

    static let attention = StatsColors(
        core: PaletteColor(1.000, 0.731, 0.178),
        ring: PaletteColor(0.943, 0.592, 0.152),
        highlight: PaletteColor(1.000, 0.900, 0.620),
        glow: PaletteColor(1.000, 0.698, 0.230)
    )

    static let critical = StatsColors(
        core: PaletteColor(1.000, 0.359, 0.304),
        ring: PaletteColor(0.880, 0.249, 0.208),
        highlight: PaletteColor(1.000, 0.689, 0.645),
        glow: PaletteColor(1.000, 0.358, 0.280)
    )

    static let ghost = PaletteColor(0.600, 0.760, 0.900)
    static let labelTint = PaletteColor(0.640, 0.780, 0.900)

    static func colors(for level: ThresholdLevel) -> StatsColors {
        switch level {
        case .calm:
            return calm
        case .attention:
            return attention
        case .critical:
            return critical
        }
    }
}
