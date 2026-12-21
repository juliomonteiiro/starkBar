import CoreGraphics
import Foundation

enum MascotGeometry {
    private enum Checkmark {
        static let start = CGPoint(x: -3.3, y: -0.1)
        static let knee = CGPoint(x: -1.1, y: -2.5)
        static let end = CGPoint(x: 3.4, y: 2.7)
    }

    private enum Cross {
        static let reach: CGFloat = 2.8
    }

    private enum TickMarks {
        static let majorEvery = 4
        static let majorExtension: CGFloat = 0.4
    }

    private enum Rays {
        static let jitterAmplitude: CGFloat = 0.21
        static let jitterFrequency: CGFloat = 2.3
    }

    private enum Web {
        static let angleJitter: CGFloat = 0.6
        static let chordSkip = 3
        static let hubEvery = 3
    }

    static let defaultBlobSamples = 36

    static func circle(center: CGPoint, radius: CGFloat) -> CGPath {
        CGPath(
            ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2),
            transform: nil
        )
    }

    static func ellipse(center: CGPoint, radiusX: CGFloat, radiusY: CGFloat, rotation: CGFloat) -> CGPath {
        var transform = CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: rotation)
            .translatedBy(x: -center.x, y: -center.y)
        return CGPath(
            ellipseIn: CGRect(
                x: center.x - radiusX,
                y: center.y - radiusY,
                width: radiusX * 2,
                height: radiusY * 2
            ),
            transform: &transform
        )
    }

    static func arc(center: CGPoint, radius: CGFloat, start: CGFloat, end: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: end < start)
        return path
    }

    static func segmentedRing(center: CGPoint, radius: CGFloat, segments: Int, gap: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let sweep = (.pi * 2 / CGFloat(segments)) - gap
        for index in 0..<segments {
            let start = CGFloat(index) / CGFloat(segments) * .pi * 2 - .pi / 2
            path.addArc(center: center, radius: radius, startAngle: start, endAngle: start + sweep, clockwise: false)
        }
        return path
    }

    static func tickMarks(center: CGPoint, inner: CGFloat, outer: CGFloat, count: Int) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<count {
            let angle = CGFloat(index) / CGFloat(count) * .pi * 2 - .pi / 2
            let reach = index.isMultiple(of: TickMarks.majorEvery) ? outer + TickMarks.majorExtension : outer
            addRay(to: path, center: center, angle: angle, inner: inner, outer: reach)
        }
        return path
    }

    static func spokes(center: CGPoint, inner: CGFloat, outer: CGFloat, count: Int) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<count {
            addRay(to: path, center: center, angle: CGFloat(index) / CGFloat(count) * .pi * 2, inner: inner, outer: outer)
        }
        return path
    }

    static func rays(center: CGPoint, inner: CGFloat, outers: [CGFloat]) -> CGPath {
        let path = CGMutablePath()
        for (index, outer) in outers.enumerated() {
            let wobble = Rays.jitterAmplitude * sin(CGFloat(index) * Rays.jitterFrequency)
            let angle = CGFloat(index) / CGFloat(outers.count) * .pi * 2 + wobble
            addRay(to: path, center: center, angle: angle, inner: inner, outer: outer)
        }
        return path
    }

    struct Harmonic: Sendable {
        var order: Int
        var amplitude: CGFloat
        var phase: CGFloat
    }

    static func blob(
        center: CGPoint,
        radius: CGFloat,
        harmonics: [Harmonic],
        samples: Int = defaultBlobSamples,
        radialOffset: CGFloat = 0,
        reversed: Bool = false
    ) -> CGPath {
        var points = (0..<samples).map { index -> CGPoint in
            let angle = CGFloat(index) / CGFloat(samples) * .pi * 2
            let deformation = harmonics.reduce(1) { total, harmonic in
                total + harmonic.amplitude * cos(CGFloat(harmonic.order) * angle + harmonic.phase)
            }
            let distance = radius * deformation + radialOffset
            return CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
        }
        if reversed {
            points.reverse()
        }
        let path = CGMutablePath()
        path.move(to: points[0])
        for index in 0..<samples {
            let previous = points[(index + samples - 1) % samples]
            let current = points[index]
            let next = points[(index + 1) % samples]
            let following = points[(index + 2) % samples]
            path.addCurve(
                to: next,
                control1: CGPoint(x: current.x + (next.x - previous.x) / 6, y: current.y + (next.y - previous.y) / 6),
                control2: CGPoint(x: next.x - (following.x - current.x) / 6, y: next.y - (following.y - current.y) / 6)
            )
        }
        path.closeSubpath()
        return path
    }

    static func blobOutline(
        center: CGPoint,
        radius: CGFloat,
        harmonics: [Harmonic],
        halfWidth: CGFloat,
        samples: Int = defaultBlobSamples
    ) -> CGPath {
        let path = CGMutablePath()
        path.addPath(blob(center: center, radius: radius, harmonics: harmonics, samples: samples, radialOffset: halfWidth))
        path.addPath(blob(center: center, radius: radius, harmonics: harmonics, samples: samples, radialOffset: -halfWidth, reversed: true))
        return path
    }

    static func web(center: CGPoint, nodes: Int, innerRadius: CGFloat, outerRadius: CGFloat, seed: UInt64) -> CGPath {
        var generator = SeededGenerator(seed: seed)
        let points = (0..<nodes).map { index -> CGPoint in
            let angle = (CGFloat(index) + generator.next() * Web.angleJitter) / CGFloat(nodes) * .pi * 2
            let radius = innerRadius + (outerRadius - innerRadius) * generator.next()
            return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }
        let path = CGMutablePath()
        for index in 0..<nodes {
            path.move(to: points[index])
            path.addLine(to: points[(index + 1) % nodes])
            path.move(to: points[index])
            path.addLine(to: points[(index + Web.chordSkip) % nodes])
            if index.isMultiple(of: Web.hubEvery) {
                path.move(to: points[index])
                path.addLine(to: center)
            }
        }
        return path
    }

    static func scatter(
        center: CGPoint,
        count: Int,
        minRadius: CGFloat,
        maxRadius: CGFloat,
        dotDiameter size: CGFloat,
        seed: UInt64
    ) -> CGPath {
        var generator = SeededGenerator(seed: seed)
        let path = CGMutablePath()
        for _ in 0..<count {
            let angle = generator.next() * .pi * 2
            let radius = minRadius + (maxRadius - minRadius) * generator.next()
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            path.addEllipse(in: CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size))
        }
        return path
    }

    static func checkmark(center: CGPoint) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x + Checkmark.start.x, y: center.y + Checkmark.start.y))
        path.addLine(to: CGPoint(x: center.x + Checkmark.knee.x, y: center.y + Checkmark.knee.y))
        path.addLine(to: CGPoint(x: center.x + Checkmark.end.x, y: center.y + Checkmark.end.y))
        return path
    }

    static func cross(center: CGPoint) -> CGPath {
        let path = CGMutablePath()
        let reach = Cross.reach
        path.move(to: CGPoint(x: center.x - reach, y: center.y - reach))
        path.addLine(to: CGPoint(x: center.x + reach, y: center.y + reach))
        path.move(to: CGPoint(x: center.x - reach, y: center.y + reach))
        path.addLine(to: CGPoint(x: center.x + reach, y: center.y - reach))
        return path
    }

    private struct SeededGenerator {
        var state: UInt64

        init(seed: UInt64) {
            state = seed &* 0x9E37_79B9_7F4A_7C15 | 1
        }

        mutating func next() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) & 0x7FFF_FFFF) / CGFloat(0x7FFF_FFFF)
        }
    }

    private static func addRay(to path: CGMutablePath, center: CGPoint, angle: CGFloat, inner: CGFloat, outer: CGFloat) {
        path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
        path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
    }
}
