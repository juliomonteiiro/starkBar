import Foundation

@MainActor
protocol PresentationSurfaceController: AnyObject {
    var surface: PresentationSurface { get }
    var isPresented: Bool { get }
    var staysPresentWhenIdle: Bool { get }
    var onTap: (@MainActor (MascotKind) -> Void)? { get set }

    func show()
    func hide()
    func recover()
    func update(lanes: [AgentLane])
    func apply(preferences: StarkBarPreferences)
    func refreshMotion()
    func pulseActivity(for mascot: MascotKind)
    func glitchFailure(for mascot: MascotKind)
}

@MainActor
protocol UserVisibilityControlling: PresentationSurfaceController {
    var isHiddenByUser: Bool { get set }
    var onUserVisibilityChange: (@MainActor (Bool) -> Void)? { get set }
}
