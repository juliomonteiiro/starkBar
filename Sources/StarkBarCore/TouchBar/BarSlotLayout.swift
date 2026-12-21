import CoreGraphics
import Foundation

struct BarSlotLayout: Equatable, Sendable {
    static let naturalSide: CGFloat = HologramMetrics.grid
    static let naturalSpacing: CGFloat = 4
    static let compactSpacing: CGFloat = 3
    static let edgeInset: CGFloat = 2
    static let widthBudget: CGFloat = 150
    static let minimumSide: CGFloat = 16
    static let sideStep: CGFloat = 0.5

    let count: Int
    let side: CGFloat
    let spacing: CGFloat

    var width: CGFloat {
        let slots = CGFloat(count)
        return Self.edgeInset * 2 + side * slots + spacing * (slots - 1)
    }

    var size: CGSize {
        CGSize(width: width, height: Self.naturalSide)
    }

    var pitch: CGFloat {
        side + spacing
    }

    var scale: CGFloat {
        side / Self.naturalSide
    }

    var isCompressed: Bool {
        side < Self.naturalSide
    }

    static func make(forCount requested: Int) -> BarSlotLayout {
        let count = max(requested, 1)
        let natural = BarSlotLayout(count: count, side: naturalSide, spacing: naturalSpacing)
        guard natural.width > widthBudget else {
            return natural
        }
        let gaps = CGFloat(count - 1)
        let room = widthBudget - edgeInset * 2 - compactSpacing * gaps
        let fitted = (room / CGFloat(count) / sideStep).rounded(.down) * sideStep
        return BarSlotLayout(count: count, side: max(minimumSide, min(naturalSide, fitted)), spacing: compactSpacing)
    }

    func originX(at index: Int) -> CGFloat {
        Self.edgeInset + CGFloat(index) * pitch
    }
}
