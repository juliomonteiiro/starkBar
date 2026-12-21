import CoreGraphics

enum RotationClock {
    case outer
    case inner
    case particle
    case still
}

struct Spin {
    var clock: RotationClock
    var speedMultiplier: CGFloat = 1
    var clockwise = true
}

enum LayerTint {
    case core
    case ring
    case highlight
    case nucleusWhite
    case mindStone
}

enum LayerDecoration {
    case morph(target: CGPath, periodFactor: Double)
    case twinkle
    case breathe
}

enum LayerStyle {
    case stroke
    case fill
}

struct LayerSpec {
    static let miterLimit: CGFloat = 10

    let name: String
    let path: CGPath
    let lineWidth: CGFloat
    let style: LayerStyle
    let tint: LayerTint
    let alpha: CGFloat
    let spin: Spin?
    let decoration: LayerDecoration?
    let glowPath: CGPath
    let glowMorphTarget: CGPath?

    init(
        name: String,
        path: CGPath,
        lineWidth: CGFloat,
        style: LayerStyle = .stroke,
        tint: LayerTint,
        alpha: CGFloat = 1,
        spin: Spin? = nil,
        decoration: LayerDecoration? = nil,
        glow: Glow? = nil
    ) {
        self.name = name
        self.path = path
        self.lineWidth = lineWidth
        self.style = style
        self.tint = tint
        self.alpha = alpha
        self.spin = spin
        self.decoration = decoration
        if let glow {
            glowPath = glow.path
            glowMorphTarget = glow.morphTarget
        } else if case .morph(let target, _) = decoration {
            glowPath = Self.glowOutline(of: path, lineWidth: lineWidth, style: style)
            glowMorphTarget = Self.glowOutline(of: target, lineWidth: lineWidth, style: style)
        } else {
            glowPath = Self.glowOutline(of: path, lineWidth: lineWidth, style: style)
            glowMorphTarget = nil
        }
    }

    struct Glow {
        let path: CGPath
        let morphTarget: CGPath?
    }

    private static func glowOutline(of path: CGPath, lineWidth: CGFloat, style: LayerStyle) -> CGPath {
        switch style {
        case .fill:
            return path
        case .stroke:
            return path.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: miterLimit)
        }
    }
}

@MainActor
protocol MascotRig {
    var mascot: MascotKind { get }
    var scanRadius: CGFloat { get }
    var ringRadius: CGFloat { get }
    var layers: [LayerSpec] { get }
}

@MainActor
enum MascotRigs {
    static let jarvis = JarvisRig()
    static let ultron = UltronRig()
    static let friday = FridayRig()
    static let edith = EdithRig()
    static let vision = VisionRig()

    static func rig(for mascot: MascotKind) -> any MascotRig {
        switch mascot {
        case .jarvis:
            return jarvis
        case .ultron:
            return ultron
        case .friday:
            return friday
        case .edith:
            return edith
        case .vision:
            return vision
        }
    }
}

@MainActor
struct JarvisRig: MascotRig {
    let mascot = MascotKind.jarvis
    let scanRadius: CGFloat = 9.55
    let ringRadius: CGFloat = 12.15
    let layers: [LayerSpec]

    init() {
        let center = HologramMetrics.center
        layers = [
            LayerSpec(
                name: "spokes",
                path: MascotGeometry.spokes(center: center, inner: 4.4, outer: 12.6, count: 8),
                lineWidth: 0.45,
                tint: .ring,
                alpha: 0.55,
                spin: Spin(clock: .outer, speedMultiplier: 1.45, clockwise: false)
            ),
            LayerSpec(
                name: "equator",
                path: MascotGeometry.ellipse(center: center, radiusX: 11.3, radiusY: 4.3, rotation: .pi / 10),
                lineWidth: 0.7,
                tint: .core,
                alpha: 0.9,
                spin: Spin(clock: .particle)
            ),
            LayerSpec(
                name: "orbit",
                path: MascotGeometry.ellipse(center: center, radiusX: 10.6, radiusY: 6.4, rotation: -.pi / 3.2),
                lineWidth: 0.65,
                tint: .highlight,
                alpha: 0.78,
                spin: Spin(clock: .inner, speedMultiplier: 1.3, clockwise: false)
            ),
            LayerSpec(
                name: "ticks",
                path: MascotGeometry.tickMarks(center: center, inner: 12.55, outer: 13.75, count: 16),
                lineWidth: 0.7,
                tint: .highlight,
                alpha: 0.82,
                spin: Spin(clock: .outer, speedMultiplier: 1.2)
            ),
            LayerSpec(
                name: "outer-arc",
                path: MascotGeometry.segmentedRing(center: center, radius: 12.15, segments: 3, gap: .pi / 7.5),
                lineWidth: 1.05,
                tint: .highlight,
                spin: Spin(clock: .outer)
            ),
            LayerSpec(
                name: "mid-arc",
                path: MascotGeometry.segmentedRing(center: center, radius: 8.15, segments: 4, gap: .pi / 6.2),
                lineWidth: 0.95,
                tint: .core,
                spin: Spin(clock: .inner, clockwise: false)
            ),
            LayerSpec(
                name: "inner-ring",
                path: MascotGeometry.circle(center: center, radius: 5.35),
                lineWidth: 0.7,
                tint: .highlight,
                alpha: 0.88
            )
        ]
    }
}

@MainActor
struct UltronRig: MascotRig {
    let mascot = MascotKind.ultron
    let scanRadius: CGFloat = 10.2
    let ringRadius: CGFloat = 13.2
    let layers: [LayerSpec]

    private static let outerHarmonics = [
        MascotGeometry.Harmonic(order: 3, amplitude: 0.09, phase: 0.4),
        MascotGeometry.Harmonic(order: 5, amplitude: 0.06, phase: 1.7),
        MascotGeometry.Harmonic(order: 2, amplitude: 0.05, phase: 2.9)
    ]
    private static let middleHarmonics = [
        MascotGeometry.Harmonic(order: 4, amplitude: 0.10, phase: 0.8),
        MascotGeometry.Harmonic(order: 3, amplitude: 0.07, phase: 2.2),
        MascotGeometry.Harmonic(order: 6, amplitude: 0.04, phase: 0.3)
    ]
    private static let innerHarmonics = [
        MascotGeometry.Harmonic(order: 3, amplitude: 0.12, phase: 1.1),
        MascotGeometry.Harmonic(order: 5, amplitude: 0.06, phase: 2.5)
    ]
    private static let flareLengths: [CGFloat] = [5.4, 3.2, 6.0, 3.0, 4.8, 3.4, 5.6, 3.1]
    private static let driftAmplitudeFactor: CGFloat = 1.35
    private static let driftPhaseShift: CGFloat = 1.9

    init() {
        let center = HologramMetrics.center
        layers = [
            LayerSpec(
                name: "web",
                path: MascotGeometry.web(center: center, nodes: 18, innerRadius: 4.2, outerRadius: 12.0, seed: 7),
                lineWidth: 0.35,
                tint: .ring,
                alpha: 0.85,
                spin: Spin(clock: .outer, speedMultiplier: 4, clockwise: false)
            ),
            LayerSpec(
                name: "dust",
                path: MascotGeometry.scatter(
                    center: center,
                    count: 28,
                    minRadius: 3.0,
                    maxRadius: 13.4,
                    dotDiameter: 1.15,
                    seed: 3
                ),
                lineWidth: 0,
                style: .fill,
                tint: .highlight,
                spin: Spin(clock: .still),
                decoration: .twinkle
            ),
            Self.membrane(
                name: "outer-membrane",
                radius: 11.4,
                harmonics: Self.outerHarmonics,
                lineWidth: 0.95,
                tint: .highlight,
                alpha: 0.95,
                periodFactor: 1.0
            ),
            Self.membrane(
                name: "middle-membrane",
                radius: 8.8,
                harmonics: Self.middleHarmonics,
                lineWidth: 0.8,
                tint: .core,
                alpha: 1,
                periodFactor: 1.35
            ),
            Self.membrane(
                name: "inner-membrane",
                radius: 6.0,
                harmonics: Self.innerHarmonics,
                lineWidth: 0.75,
                tint: .highlight,
                alpha: 0.9,
                periodFactor: 0.8
            ),
            LayerSpec(
                name: "flare",
                path: MascotGeometry.rays(center: center, inner: 1.0, outers: Self.flareLengths),
                lineWidth: 0.55,
                tint: .nucleusWhite,
                alpha: 0.85,
                spin: Spin(clock: .still),
                decoration: .breathe
            )
        ]
    }

    private static func membrane(
        name: String,
        radius: CGFloat,
        harmonics: [MascotGeometry.Harmonic],
        lineWidth: CGFloat,
        tint: LayerTint,
        alpha: CGFloat,
        periodFactor: Double
    ) -> LayerSpec {
        let center = HologramMetrics.center
        let drifted = harmonics.map {
            MascotGeometry.Harmonic(
                order: $0.order,
                amplitude: $0.amplitude * driftAmplitudeFactor,
                phase: $0.phase + driftPhaseShift
            )
        }
        return LayerSpec(
            name: name,
            path: MascotGeometry.blob(center: center, radius: radius, harmonics: harmonics),
            lineWidth: lineWidth,
            tint: tint,
            alpha: alpha,
            spin: Spin(clock: .still),
            decoration: .morph(
                target: MascotGeometry.blob(center: center, radius: radius, harmonics: drifted),
                periodFactor: periodFactor
            ),
            glow: LayerSpec.Glow(
                path: MascotGeometry.blobOutline(center: center, radius: radius, harmonics: harmonics, halfWidth: lineWidth / 2),
                morphTarget: MascotGeometry.blobOutline(center: center, radius: radius, harmonics: drifted, halfWidth: lineWidth / 2)
            )
        )
    }
}
