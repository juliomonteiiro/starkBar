import Foundation

struct PresentationResolution: Equatable, Sendable {
    enum Reason: Equatable, Sendable {
        case chosen
        case automaticWithTouchBar
        case automaticWithoutTouchBar
        case touchBarUnavailable
    }

    var requested: PresentationSurface
    var active: PresentationSurface
    var reason: Reason

    var fellBackFromTouchBar: Bool {
        reason == .touchBarUnavailable
    }

    static func resolve(requested: PresentationSurface, touchBarUsable: Bool) -> PresentationResolution {
        switch requested {
        case .automatico:
            return PresentationResolution(
                requested: requested,
                active: requested.resolved(hasTouchBar: touchBarUsable),
                reason: touchBarUsable ? .automaticWithTouchBar : .automaticWithoutTouchBar
            )
        case .touchBar where !touchBarUsable:
            return PresentationResolution(requested: requested, active: .hudFlutuante, reason: .touchBarUnavailable)
        case .touchBar, .hudFlutuante, .barraDeMenus:
            return PresentationResolution(requested: requested, active: requested, reason: .chosen)
        }
    }
}
