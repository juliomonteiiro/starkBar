import AppKit

@MainActor
protocol MotionPreferenceProviding: AnyObject {
    var reducesMotion: Bool { get }
}

@MainActor
final class SystemMotionPreference: MotionPreferenceProviding {
    var forcesReducedMotion = false

    var reducesMotion: Bool {
        forcesReducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

@MainActor
enum MotionPolicy {
    static let system = SystemMotionPreference()

    static var forcesReducedMotion: Bool {
        get { system.forcesReducedMotion }
        set { system.forcesReducedMotion = newValue }
    }

    static var reducesMotion: Bool {
        system.reducesMotion
    }
}
