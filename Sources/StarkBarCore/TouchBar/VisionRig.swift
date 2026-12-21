import CoreGraphics

@MainActor
struct VisionRig: MascotRig {
    let mascot = MascotKind.vision
    let scanRadius: CGFloat = 8.2
    let ringRadius: CGFloat = 12.4
    let layers: [LayerSpec]

    private static let outerRingRadius: CGFloat = 12.4
    private static let innerRingRadius: CGFloat = 10.5
    private static let bandRadius: CGFloat = 8.2
    private static let majorSatelliteRadius: CGFloat = 11.45
    private static let stoneRayLengths: [CGFloat] = [5.4, 3.6, 5.4, 3.6, 5.4, 3.6, 5.4, 3.6]

    init() {
        let center = HologramMetrics.center
        layers = [
            LayerSpec(
                name: "outer-ring",
                path: MascotGeometry.segmentedRing(center: center, radius: Self.outerRingRadius, segments: 2, gap: 0.55),
                lineWidth: 1.0,
                tint: .highlight,
                spin: Spin(clock: .outer)
            ),
            LayerSpec(
                name: "band",
                path: MascotGeometry.circle(center: center, radius: Self.bandRadius),
                lineWidth: 0.5,
                tint: .ring,
                alpha: 0.55,
                spin: Spin(clock: .still)
            ),
            LayerSpec(
                name: "inner-ring",
                path: MascotGeometry.segmentedRing(center: center, radius: Self.innerRingRadius, segments: 3, gap: 0.5),
                lineWidth: 0.9,
                tint: .core,
                spin: Spin(clock: .inner, clockwise: false)
            ),
            LayerSpec(
                name: "minor-satellite",
                path: MascotGeometry.dot(center: center, orbitRadius: Self.bandRadius, angle: .pi * 0.85, diameter: 1.3),
                lineWidth: 0,
                style: .fill,
                tint: .highlight,
                alpha: 0.9,
                spin: Spin(clock: .particle, speedMultiplier: 0.7, clockwise: false)
            ),
            LayerSpec(
                name: "major-satellite",
                path: MascotGeometry.dot(center: center, orbitRadius: Self.majorSatelliteRadius, angle: -.pi / 4, diameter: 2.7),
                lineWidth: 0,
                style: .fill,
                tint: .nucleusWhite,
                spin: Spin(clock: .particle)
            ),
            LayerSpec(
                name: "mind-stone",
                path: MascotGeometry.starburst(center: center, inner: 2.7, outers: Self.stoneRayLengths, rotation: .pi / 4),
                lineWidth: 0.75,
                tint: .mindStone,
                alpha: 0.95,
                spin: Spin(clock: .still),
                decoration: .breathe
            )
        ]
    }
}
