import Foundation

struct AgentPalette: Sendable {
    let active: MascotPalette
    let waiting: MascotPalette
    let satellite: PaletteColor

    static let jarvis = AgentPalette(
        active: MascotPalette(
            core: PaletteColor(1.000, 0.681, 0.205),
            ring: PaletteColor(0.943, 0.592, 0.152),
            highlight: PaletteColor(1.000, 0.881, 0.552),
            glow: PaletteColor(1.000, 0.698, 0.230)
        ),
        waiting: MascotPalette(
            core: PaletteColor(0.331, 0.789, 1.000),
            ring: PaletteColor(0.193, 0.604, 0.961),
            highlight: PaletteColor(0.851, 0.960, 1.000),
            glow: PaletteColor(0.398, 0.822, 1.000)
        ),
        satellite: PaletteColor(1.000, 0.831, 0.369)
    )

    static let ultron = AgentPalette(
        active: MascotPalette(
            core: PaletteColor(0.178, 0.723, 1.000),
            ring: PaletteColor(0.071, 0.535, 0.985),
            highlight: PaletteColor(0.673, 0.957, 1.000),
            glow: PaletteColor(0.201, 0.773, 1.000)
        ),
        waiting: MascotPalette(
            core: PaletteColor(0.790, 0.665, 1.000),
            ring: PaletteColor(0.595, 0.470, 0.969),
            highlight: PaletteColor(0.921, 0.876, 1.000),
            glow: PaletteColor(0.721, 0.596, 1.000)
        ),
        satellite: PaletteColor(0.344, 0.916, 1.000)
    )

    static let friday = AgentPalette(
        active: MascotPalette(
            core: PaletteColor(0.880, 0.900, 0.930),
            ring: PaletteColor(0.560, 0.600, 0.670),
            highlight: PaletteColor(0.970, 0.980, 0.995),
            glow: PaletteColor(0.780, 0.820, 0.880)
        ),
        waiting: MascotPalette(
            core: PaletteColor(1.000, 0.600, 0.800),
            ring: PaletteColor(0.880, 0.420, 0.660),
            highlight: PaletteColor(1.000, 0.860, 0.930),
            glow: PaletteColor(1.000, 0.580, 0.780)
        ),
        satellite: PaletteColor(0.580, 0.640, 0.740)
    )

    static let edith = AgentPalette(
        active: MascotPalette(
            core: PaletteColor(0.590, 0.470, 1.000),
            ring: PaletteColor(0.330, 0.300, 0.950),
            highlight: PaletteColor(0.740, 0.700, 1.000),
            glow: PaletteColor(0.540, 0.450, 1.000)
        ),
        waiting: MascotPalette(
            core: PaletteColor(1.000, 0.660, 0.300),
            ring: PaletteColor(0.920, 0.500, 0.160),
            highlight: PaletteColor(1.000, 0.880, 0.680),
            glow: PaletteColor(1.000, 0.640, 0.260)
        ),
        satellite: PaletteColor(0.500, 0.420, 1.000)
    )

    static let vision = AgentPalette(
        active: MascotPalette(
            core: PaletteColor(0.110, 0.760, 0.700),
            ring: PaletteColor(0.050, 0.540, 0.540),
            highlight: PaletteColor(0.540, 0.970, 0.800),
            glow: PaletteColor(0.140, 0.800, 0.740)
        ),
        waiting: MascotPalette(
            core: PaletteColor(0.980, 0.880, 0.340),
            ring: PaletteColor(0.800, 0.700, 0.160),
            highlight: PaletteColor(1.000, 0.960, 0.700),
            glow: PaletteColor(0.980, 0.860, 0.300)
        ),
        satellite: PaletteColor(0.220, 0.780, 0.600)
    )
}
