import Foundation

protocol LocalEventServing: AnyObject, Sendable {
    var port: UInt16 { get }
    var state: LocalHTTPServerState { get }
    var isRunning: Bool { get }
    var onEvent: (@Sendable (AgentSource, Data) -> Void)? { get set }
    var onStateChange: (@Sendable (LocalHTTPServerState) -> Void)? { get set }

    func start() throws
    func stop()
}

extension LocalHTTPServer: LocalEventServing {}

@MainActor
protocol ExternalOpening: AnyObject {
    func open(url: URL) -> Bool
    func copyToPasteboard(_ text: String)
}

extension SystemTapActionSystem: ExternalOpening {}

protocol PreferencesPersisting: AnyObject, Sendable {
    func load() -> StarkBarPreferences
    func save(_ preferences: StarkBarPreferences)
}

extension PreferencesStore: PreferencesPersisting {}

@MainActor
protocol ApplicationFocusing: AnyObject {
    func focus(bundleIdentifier: String?, launchIfClosed: Bool) -> AppFocusService.Outcome
}

extension AppFocusService: ApplicationFocusing {}

@MainActor
enum TouchBarCapability {
    static let cacheLifetime: TimeInterval = 30

    private final class Cache {
        var value: Bool?
        var collectedAt = Date.distantPast
    }

    static func liveProbe(
        bridge: GlobalTouchBarPresenting,
        now: @escaping @MainActor () -> Date = { Date() },
        hardwarePresent: @escaping @Sendable () -> Bool = { EnvironmentDiagnostic.touchBarHardwarePresent() },
        serverRunning: @escaping @Sendable () -> Bool = { EnvironmentDiagnostic.touchBarServerRunning() }
    ) -> @MainActor () -> Bool {
        let cache = Cache()
        return {
            guard bridge.isAvailable else {
                return false
            }
            if let value = cache.value, now().timeIntervalSince(cache.collectedAt) < cacheLifetime {
                return value
            }
            let value = hardwarePresent() && serverRunning()
            cache.value = value
            cache.collectedAt = now()
            return value
        }
    }
}

@MainActor
struct PlatformServices {
    var makeServer: (UInt16) -> LocalEventServing
    var opener: ExternalOpening
    var focus: ApplicationFocusing
    var preferences: PreferencesPersisting
    var surfaceFactories: PresentationSurfaceFactories
    var probeTouchBar: @MainActor () -> Bool
}
