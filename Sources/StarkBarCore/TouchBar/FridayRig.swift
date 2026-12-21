import CoreGraphics

@MainActor
struct FridayRig: MascotRig {
    let mascot = MascotKind.friday
    let scanRadius: CGFloat = 9.0
    let ringRadius: CGFloat = 12.3
    let layers: [LayerSpec]

    private static let outerRadius: CGFloat = 12.3
    private static let counterRadius: CGFloat = 10.4
    private static let facetOuterRadius: CGFloat = 8.4
    private static let facetInnerRadius: CGFloat = 4.8
    private static let hexagonSides = 6

    init() {
        let center = HologramMetrics.center
        layers = [
            LayerSpec(
                name: "prism-facets",
                path: MascotGeometry.antiprism(
                    center: center,
                    outerRadius: Self.facetOuterRadius,
                    innerRadius: Self.facetInnerRadius,
                    sides: Self.hexagonSides
                ),
                lineWidth: 0.6,
                tint: .ring,
                alpha: 0.85,
                spin: Spin(clock: .particle)
            ),
            LayerSpec(
                name: "counter-hexagon",
                path: MascotGeometry.brokenPolygon(
                    center: center,
                    radius: Self.counterRadius,
                    sides: Self.hexagonSides,
                    rotation: .pi / 6,
                    keep: 0.7
                ),
                lineWidth: 0.85,
                tint: .core,
                alpha: 0.92,
                spin: Spin(clock: .inner, speedMultiplier: 1.15, clockwise: false)
            ),
            LayerSpec(
                name: "outer-hexagon",
                path: MascotGeometry.polygon(center: center, radius: Self.outerRadius, sides: Self.hexagonSides),
                lineWidth: 1.0,
                tint: .highlight,
                spin: Spin(clock: .outer)
            ),
            LayerSpec(
                name: "outer-studs",
                path: MascotGeometry.vertexDots(
                    center: center,
                    radius: Self.outerRadius,
                    sides: Self.hexagonSides,
                    rotation: 0,
                    diameter: 1.5
                ),
                lineWidth: 0,
                style: .fill,
                tint: .nucleusWhite,
                spin: Spin(clock: .outer)
            )
        ]
    }
}
