import CoreGraphics
import Foundation

extension MascotGeometry {
    static func polygonVertices(center: CGPoint, radius: CGFloat, sides: Int, rotation: CGFloat) -> [CGPoint] {
        (0..<sides).map { index in
            let angle = rotation + CGFloat(index) / CGFloat(sides) * .pi * 2 - .pi / 2
            return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }
    }

    static func polygon(center: CGPoint, radius: CGFloat, sides: Int, rotation: CGFloat = 0) -> CGPath {
        let vertices = polygonVertices(center: center, radius: radius, sides: sides, rotation: rotation)
        let path = CGMutablePath()
        path.addLines(between: vertices)
        path.closeSubpath()
        return path
    }

    static func brokenPolygon(center: CGPoint, radius: CGFloat, sides: Int, rotation: CGFloat, keep: CGFloat) -> CGPath {
        let vertices = polygonVertices(center: center, radius: radius, sides: sides, rotation: rotation)
        let margin = (1 - keep) / 2
        let path = CGMutablePath()
        for index in 0..<sides {
            let start = vertices[index]
            let end = vertices[(index + 1) % sides]
            path.move(to: lerp(start, end, margin))
            path.addLine(to: lerp(start, end, 1 - margin))
        }
        return path
    }

    static func antiprism(center: CGPoint, outerRadius: CGFloat, innerRadius: CGFloat, sides: Int) -> CGPath {
        let outer = polygonVertices(center: center, radius: outerRadius, sides: sides, rotation: 0)
        let inner = polygonVertices(center: center, radius: innerRadius, sides: sides, rotation: .pi / CGFloat(sides))
        let path = CGMutablePath()
        path.addLines(between: outer)
        path.closeSubpath()
        path.addLines(between: inner)
        path.closeSubpath()
        for index in 0..<sides {
            path.move(to: outer[index])
            path.addLine(to: inner[index])
            path.move(to: outer[index])
            path.addLine(to: inner[(index + sides - 1) % sides])
        }
        return path
    }

    static func vertexDots(center: CGPoint, radius: CGFloat, sides: Int, rotation: CGFloat, diameter: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for point in polygonVertices(center: center, radius: radius, sides: sides, rotation: rotation) {
            path.addEllipse(in: dotRect(at: point, diameter: diameter))
        }
        return path
    }

    static func star(center: CGPoint, points: Int, outerRadius: CGFloat, innerRadius: CGFloat, rotation: CGFloat = 0) -> CGPath {
        let path = CGMutablePath()
        let count = points * 2
        for index in 0..<count {
            let radius = index.isMultiple(of: 2) ? outerRadius : innerRadius
            let angle = rotation + CGFloat(index) / CGFloat(count) * .pi * 2 - .pi / 2
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }

    static func bracketArcs(center: CGPoint, radius: CGFloat, count: Int, sweep: CGFloat, offset: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<count {
            let middle = offset + CGFloat(index) / CGFloat(count) * .pi * 2
            path.addArc(
                center: center,
                radius: radius,
                startAngle: middle - sweep / 2,
                endAngle: middle + sweep / 2,
                clockwise: false
            )
        }
        return path
    }

    static func dot(center: CGPoint, orbitRadius: CGFloat, angle: CGFloat, diameter: CGFloat) -> CGPath {
        let point = CGPoint(x: center.x + cos(angle) * orbitRadius, y: center.y + sin(angle) * orbitRadius)
        return CGPath(ellipseIn: dotRect(at: point, diameter: diameter), transform: nil)
    }

    static func starburst(center: CGPoint, inner: CGFloat, outers: [CGFloat], rotation: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for (index, outer) in outers.enumerated() {
            let angle = rotation + CGFloat(index) / CGFloat(outers.count) * .pi * 2
            path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
            path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
        }
        return path
    }

    private static func lerp(_ start: CGPoint, _ end: CGPoint, _ fraction: CGFloat) -> CGPoint {
        CGPoint(x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction)
    }

    private static func dotRect(at point: CGPoint, diameter: CGFloat) -> CGRect {
        CGRect(x: point.x - diameter / 2, y: point.y - diameter / 2, width: diameter, height: diameter)
    }
}
