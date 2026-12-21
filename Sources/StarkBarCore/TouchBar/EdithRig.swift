import CoreGraphics

@MainActor
struct EdithRig: MascotRig {
    let mascot = MascotKind.edith
    let scanRadius: CGFloat = 9.4
    let ringRadius: CGFloat = 12.4
    let layers: [LayerSpec]

    private static let wideOrbitRadius: CGFloat = 10.6
    private static let tightOrbitRadius: CGFloat = 7.0
    private static let visorRadius: CGFloat = 13.0

    init() {
        let center = HologramMetrics.center
        layers = [
            LayerSpec(
                name: "particles",
                path: MascotGeometry.scatter(
                    center: center,
                    count: 14,
                    minRadius: 3.6,
                    maxRadius: 12.6,
                    dotDiameter: 0.95,
                    seed: 11
                ),
                lineWidth: 0,
                style: .fill,
                tint: .highlight,
                spin: Spin(clock: .particle),
                decoration: .twinkle
            ),
            LayerSpec(
                name: "wide-orbit",
                path: MascotGeometry.circle(center: center, radius: Self.wideOrbitRadius),
                lineWidth: 0.5,
                tint: .ring,
                alpha: 0.6,
                spin: Spin(clock: .still)
            ),
            LayerSpec(
                name: "tight-orbit",
                path: MascotGeometry.circle(center: center, radius: Self.tightOrbitRadius),
                lineWidth: 0.5,
                tint: .ring,
                alpha: 0.6,
                spin: Spin(clock: .still)
            ),
            LayerSpec(
                name: "minor-star",
                path: MascotGeometry.star(center: center, points: 4, outerRadius: 8.2, innerRadius: 2.2, rotation: .pi / 4),
                lineWidth: 0.8,
                tint: .core,
                alpha: 0.95,
                spin: Spin(clock: .inner, clockwise: false)
            ),
            LayerSpec(
                name: "major-star",
                path: MascotGeometry.star(center: center, points: 4, outerRadius: 11.8, innerRadius: 2.6),
                lineWidth: 0.95,
                tint: .highlight,
                spin: Spin(clock: .outer)
            ),
            LayerSpec(
                name: "wide-orbit-body",
                path: MascotGeometry.dot(center: center, orbitRadius: Self.wideOrbitRadius, angle: -.pi / 3, diameter: 1.9),
                lineWidth: 0,
                style: .fill,
                tint: .highlight,
                spin: Spin(clock: .inner)
            ),
            LayerSpec(
                name: "tight-orbit-body",
                path: MascotGeometry.dot(center: center, orbitRadius: Self.tightOrbitRadius, angle: .pi * 0.8, diameter: 1.4),
                lineWidth: 0,
                style: .fill,
                tint: .nucleusWhite,
                spin: Spin(clock: .particle, speedMultiplier: 0.8, clockwise: false)
            ),
            LayerSpec(
                name: "visor-arcs",
                path: MascotGeometry.bracketArcs(center: center, radius: Self.visorRadius, count: 4, sweep: 0.5, offset: .pi / 4),
                lineWidth: 1.1,
                tint: .highlight,
                alpha: 0.9,
                spin: Spin(clock: .outer, speedMultiplier: 0.7, clockwise: false)
            )
        ]
    }
}
