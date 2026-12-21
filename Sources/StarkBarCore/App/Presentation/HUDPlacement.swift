import AppKit
import Foundation

struct DisplayGeometry: Equatable, Sendable {
    var frame: CGRect
    var visibleFrame: CGRect
}

@MainActor
protocol DisplayProviding: AnyObject {
    var displays: [DisplayGeometry] { get }
}

@MainActor
final class SystemDisplayProvider: DisplayProviding {
    var displays: [DisplayGeometry] {
        NSScreen.screens.map { DisplayGeometry(frame: $0.frame, visibleFrame: $0.visibleFrame) }
    }
}

enum HUDLayout {
    static let screenMargin: CGFloat = 16
    static let baseZoom: CGFloat = 2
    static let cornerRadius: CGFloat = 14
    static let contentPadding: CGFloat = 8

    static func zoom(for size: HUDSize) -> CGFloat {
        baseZoom * CGFloat(size.scale)
    }

    static func panelSize(content: CGSize, zoom: CGFloat) -> CGSize {
        CGSize(
            width: (content.width * zoom + contentPadding * 2).rounded(.up),
            height: (content.height * zoom + contentPadding * 2).rounded(.up)
        )
    }

    static func origin(for position: HUDPosition, panelSize: CGSize, in visibleFrame: CGRect) -> CGPoint {
        let left = visibleFrame.minX + screenMargin
        let right = visibleFrame.maxX - screenMargin - panelSize.width
        let center = visibleFrame.midX - panelSize.width / 2
        let bottom = visibleFrame.minY + screenMargin
        let top = visibleFrame.maxY - screenMargin - panelSize.height
        switch position {
        case .topLeft:
            return CGPoint(x: left, y: top)
        case .topCenter:
            return CGPoint(x: center, y: top)
        case .topRight:
            return CGPoint(x: right, y: top)
        case .bottomLeft:
            return CGPoint(x: left, y: bottom)
        case .bottomCenter:
            return CGPoint(x: center, y: bottom)
        case .bottomRight:
            return CGPoint(x: right, y: bottom)
        }
    }

    static func display(containing rect: CGRect?, in displays: [DisplayGeometry]) -> DisplayGeometry? {
        guard let first = displays.first else {
            return nil
        }
        guard let rect else {
            return first
        }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        if let containing = displays.first(where: { $0.frame.contains(center) }) {
            return containing
        }
        return displays.max { overlap(rect, $0.frame) < overlap(rect, $1.frame) } ?? first
    }

    static func clamped(origin: CGPoint, panelSize: CGSize, in visibleFrame: CGRect) -> CGPoint {
        let maxX = max(visibleFrame.minX, visibleFrame.maxX - panelSize.width)
        let maxY = max(visibleFrame.minY, visibleFrame.maxY - panelSize.height)
        return CGPoint(
            x: min(max(origin.x, visibleFrame.minX), maxX),
            y: min(max(origin.y, visibleFrame.minY), maxY)
        )
    }

    private static func overlap(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
        let intersection = lhs.intersection(rhs)
        return intersection.isNull ? 0 : intersection.width * intersection.height
    }
}
