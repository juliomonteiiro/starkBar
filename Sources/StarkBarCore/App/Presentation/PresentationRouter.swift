import Foundation

@MainActor
struct PresentationSurfaceFactories {
    var makeHUD: (@MainActor () -> PresentationSurfaceController)?
    var makeMenuBar: (@MainActor () -> PresentationSurfaceController)?

    static let touchBarOnly = PresentationSurfaceFactories(makeHUD: nil, makeMenuBar: nil)
}

@MainActor
final class PresentationRouter {
    private let touchBar: PresentationSurfaceController
    private let factories: PresentationSurfaceFactories
    private let probeTouchBar: @MainActor () -> Bool
    private var created: [PresentationSurface: PresentationSurfaceController]
    private var preferences: StarkBarPreferences
    private var lanes = AgentLane.allInactive
    private var wantsPresence = false
    private(set) var touchBarUsable: Bool
    private(set) var resolution: PresentationResolution

    var onTap: (@MainActor (MascotKind) -> Void)? {
        didSet {
            created.values.forEach { $0.onTap = onTap }
        }
    }

    var onResolutionChange: (@MainActor (PresentationResolution) -> Void)?
    var onUserVisibilityChange: (@MainActor (Bool) -> Void)?
    var onHUDStateChange: (@MainActor (FloatingHUDController.PersistedState) -> Void)?
    var onSurfaceCreated: (@MainActor (PresentationSurfaceController) -> Void)?
    var onStatsVisibilityChange: (@MainActor (String, Bool) -> Void)?
    private(set) var metrics = MetricsSnapshot.empty(at: Date(timeIntervalSince1970: 0))

    init(
        touchBar: PresentationSurfaceController,
        factories: PresentationSurfaceFactories = .touchBarOnly,
        preferences: StarkBarPreferences = .standard,
        probeTouchBar: @escaping @MainActor () -> Bool = { true }
    ) {
        self.touchBar = touchBar
        self.factories = factories
        self.probeTouchBar = probeTouchBar
        self.preferences = preferences
        created = [.touchBar: touchBar]
        let usable = probeTouchBar()
        touchBarUsable = usable
        resolution = PresentationResolution.resolve(
            requested: preferences.presentation.surface,
            touchBarUsable: usable
        ).availableIn(factories)
        touchBar.apply(preferences: preferences)
        connectStats(touchBar)
    }

    var activeSurface: PresentationSurface {
        resolution.active
    }

    var activeController: PresentationSurfaceController {
        controller(for: resolution.active)
    }

    var hud: FloatingHUDController? {
        created[.hudFlutuante] as? FloatingHUDController
    }

    var isActiveHUDHiddenByUser: Bool? {
        (activeController as? UserVisibilityControlling)?.isHiddenByUser
    }

    func apply(preferences newPreferences: StarkBarPreferences) {
        let previous = preferences
        preferences = newPreferences
        if previous.presentation.surface != newPreferences.presentation.surface {
            touchBarUsable = probeTouchBar()
        }
        let next = PresentationResolution.resolve(
            requested: newPreferences.presentation.surface,
            touchBarUsable: touchBarUsable
        ).availableIn(factories)
        let changed = next != resolution
        if next.active != resolution.active {
            activate(next)
        } else {
            resolution = next
        }
        created.values.forEach { $0.apply(preferences: newPreferences) }
        if changed {
            onResolutionChange?(resolution)
        }
    }

    func refreshTouchBarAvailability() {
        touchBarUsable = probeTouchBar()
        let next = PresentationResolution.resolve(
            requested: preferences.presentation.surface,
            touchBarUsable: touchBarUsable
        ).availableIn(factories)
        guard next != resolution else {
            return
        }
        if next.active != resolution.active {
            activate(next)
        } else {
            resolution = next
        }
        onResolutionChange?(resolution)
    }

    func update(metrics snapshot: MetricsSnapshot) {
        metrics = snapshot
        created.values.compactMap { $0 as? StatsPresentingSurface }.forEach { $0.update(metrics: snapshot) }
    }

    func update(lanes newLanes: [AgentLane]) {
        lanes = newLanes
        created.values.forEach { $0.update(lanes: newLanes) }
    }

    func start() {
        let active = activeController
        if active.staysPresentWhenIdle {
            active.show()
        }
    }

    func present() {
        wantsPresence = true
        activeController.show()
    }

    func dismiss() {
        wantsPresence = false
        let active = activeController
        guard !active.staysPresentWhenIdle else {
            return
        }
        active.hide()
    }

    func recoverActive() {
        activeController.recover()
    }

    func revealForUser() {
        if let controlling = activeController as? UserVisibilityControlling {
            controlling.isHiddenByUser = false
        }
        activeController.recover()
    }

    @discardableResult
    func toggleUserVisibility() -> Bool? {
        guard let controlling = activeController as? UserVisibilityControlling else {
            return nil
        }
        controlling.isHiddenByUser.toggle()
        return controlling.isHiddenByUser
    }

    func refreshMotion() {
        created.values.forEach { $0.refreshMotion() }
    }

    func pulseActivity(for mascot: MascotKind) {
        created.values.forEach { $0.pulseActivity(for: mascot) }
    }

    func glitchFailure(for mascot: MascotKind) {
        created.values.forEach { $0.glitchFailure(for: mascot) }
    }

    func hideSecondarySurfaces() {
        wantsPresence = false
        created.values.filter { $0.surface != .touchBar }.forEach { $0.hide() }
    }

    private func activate(_ next: PresentationResolution) {
        let previous = controller(for: resolution.active)
        previous.hide()
        resolution = next
        let incoming = controller(for: next.active)
        incoming.apply(preferences: preferences)
        incoming.update(lanes: lanes)
        if wantsPresence || incoming.staysPresentWhenIdle {
            incoming.show()
        }
    }

    private func connectStats(_ controller: PresentationSurfaceController) {
        guard let presenting = controller as? StatsPresentingSurface else {
            return
        }
        let identifier = presenting.statsSurfaceID
        presenting.onStatsVisibilityChange = { [weak self] visible in
            self?.onStatsVisibilityChange?(identifier, visible)
        }
        presenting.update(metrics: metrics)
    }

    private func controller(for surface: PresentationSurface) -> PresentationSurfaceController {
        if let existing = created[surface] {
            return existing
        }
        let made: PresentationSurfaceController?
        switch surface {
        case .hudFlutuante:
            made = factories.makeHUD?()
        case .barraDeMenus:
            made = factories.makeMenuBar?()
        case .touchBar, .automatico:
            made = nil
        }
        guard let made else {
            return touchBar
        }
        made.onTap = onTap
        (made as? UserVisibilityControlling)?.onUserVisibilityChange = { [weak self] hidden in
            self?.onUserVisibilityChange?(hidden)
        }
        (made as? FloatingHUDController)?.onPersistedStateChange = { [weak self] state in
            self?.onHUDStateChange?(state)
        }
        made.apply(preferences: preferences)
        made.update(lanes: lanes)
        connectStats(made)
        created[surface] = made
        onSurfaceCreated?(made)
        return made
    }
}

extension PresentationResolution {
    @MainActor
    fileprivate func availableIn(_ factories: PresentationSurfaceFactories) -> PresentationResolution {
        switch active {
        case .hudFlutuante where factories.makeHUD == nil, .barraDeMenus where factories.makeMenuBar == nil:
            return PresentationResolution(requested: requested, active: .touchBar, reason: reason)
        case .touchBar, .hudFlutuante, .barraDeMenus, .automatico:
            return self
        }
    }
}
