import AppKit
@testable import StarkBarCore

@MainActor
final class FakePresentationSurface: PresentationSurfaceController {
    let surface: PresentationSurface
    var staysPresentWhenIdle: Bool
    var onTap: (@MainActor (MascotKind) -> Void)?
    private(set) var isPresented = false
    private(set) var showCount = 0
    private(set) var hideCount = 0
    private(set) var recoverCount = 0
    private(set) var receivedLanes: [[AgentLane]] = []
    private(set) var receivedPreferences: [StarkBarPreferences] = []
    private(set) var motionRefreshCount = 0
    private(set) var pulses: [MascotKind] = []
    private(set) var glitches: [MascotKind] = []

    init(_ surface: PresentationSurface, staysPresentWhenIdle: Bool = false) {
        self.surface = surface
        self.staysPresentWhenIdle = staysPresentWhenIdle
    }

    func show() {
        showCount += 1
        isPresented = true
    }

    func hide() {
        hideCount += 1
        isPresented = false
    }

    func recover() {
        recoverCount += 1
    }

    func update(lanes: [AgentLane]) {
        receivedLanes.append(lanes)
    }

    func apply(preferences: StarkBarPreferences) {
        receivedPreferences.append(preferences)
    }

    func refreshMotion() {
        motionRefreshCount += 1
    }

    func pulseActivity(for mascot: MascotKind) {
        pulses.append(mascot)
    }

    func glitchFailure(for mascot: MascotKind) {
        glitches.append(mascot)
    }
}

@MainActor
final class FakeDisplays: DisplayProviding {
    var displays: [DisplayGeometry]

    init(_ displays: [DisplayGeometry]) {
        self.displays = displays
    }

    static let laptop = DisplayGeometry(
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 80, width: 1440, height: 795)
    )

    static let external = DisplayGeometry(
        frame: CGRect(x: 1440, y: 0, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 1440, y: 0, width: 2560, height: 1415)
    )
}

@MainActor
final class FakeMotionPreference: MotionPreferenceProviding {
    var reducesMotion: Bool

    init(reducesMotion: Bool = true) {
        self.reducesMotion = reducesMotion
    }
}

@MainActor
enum PresentationTestEnvironment {
    static func hologram(reducesMotion: Bool = true) -> HologramEnvironment {
        HologramEnvironment(
            motion: FakeMotionPreference(reducesMotion: reducesMotion),
            windowNotifications: NotificationCenter(),
            workspaceNotifications: NotificationCenter(),
            isWindowVisible: { _ in true }
        )
    }
}

func presentationPreferences(
    surface: PresentationSurface = .automatico,
    position: HUDPosition = .bottomCenter,
    size: HUDSize = .medium
) -> StarkBarPreferences {
    var preferences = StarkBarPreferences()
    preferences.presentation = PresentationPreferences(surface: surface, hudPosition: position, hudSize: size)
    return preferences
}
