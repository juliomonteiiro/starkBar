import AppKit
import QuartzCore
@testable import StarkBarCore

@MainActor
extension HologramView {
    var isAnimating: Bool {
        animator.isAnimating
    }

    var spinners: [GeometryPart] {
        stack.spinners
    }

    var geometryLayers: [CAShapeLayer] {
        stack.geometryLayers
    }

    var satelliteCount: Int {
        stack.satellites.count
    }

    var visibleSatelliteCount: Int {
        stack.satellites.visibleCount
    }

    var isOrbiting: Bool {
        stack.satellites.isOrbiting
    }

    var orbitingSatelliteCount: Int {
        stack.satellites.orbitingCount
    }

    var satelliteDotScales: [CGFloat] {
        stack.satellites.dotScales
    }

    var isGlitching: Bool {
        stack.glitch.isPlaying
    }

    var allLayers: [CALayer] {
        var result: [CALayer] = []
        func visit(_ layer: CALayer) {
            result.append(layer)
            layer.sublayers?.forEach(visit)
        }
        visit(stack.contentLayer)
        return result
    }

    var animationKeysByLayer: [(layer: CALayer, keys: [String])] {
        allLayers.compactMap { layer in
            guard let keys = layer.animationKeys(), !keys.isEmpty else {
                return nil
            }
            return (layer, keys)
        }
    }

    var infiniteAnimationKeys: [String] {
        allLayers.flatMap { layer in
            (layer.animationKeys() ?? []).filter { key in
                layer.animation(forKey: key)?.repeatCount == .infinity
            }
        }
    }
}
