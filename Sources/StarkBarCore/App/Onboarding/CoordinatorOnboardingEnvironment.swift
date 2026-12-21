import Foundation

@MainActor
final class CoordinatorOnboardingEnvironment: OnboardingEnvironment {
    private let coordinator: AssistantCoordinator
    private let host: PreferencesHost
    let hookActions: HookActionsPresenter

    init(coordinator: AssistantCoordinator, host: PreferencesHost, hookActions: HookActionsPresenter) {
        self.coordinator = coordinator
        self.host = host
        self.hookActions = hookActions
    }

    var globalIntegrationAvailable: Bool {
        coordinator.globalBridge.isAvailable
    }

    var preferences: StarkBarPreferences {
        host.currentPreferences
    }

    func updatePreferences(_ mutate: (inout StarkBarPreferences) -> Void) {
        var updated = host.currentPreferences
        mutate(&updated)
        host.preferencesWindow(didChange: updated.sanitized())
    }

    var serverState: LocalHTTPServerState {
        coordinator.serverState
    }

    var serverPort: UInt16 {
        coordinator.preferences.serverPort
    }

    func touchBarHardwarePresent() async -> Bool {
        await Task.detached(priority: .userInitiated) {
            EnvironmentDiagnostic.touchBarHardwarePresent()
        }.value
    }

    func runDemo() {
        coordinator.runDemo()
    }

    func completeOnboarding() {
        var preferences = host.currentPreferences
        guard !preferences.hasCompletedOnboarding else {
            return
        }
        preferences.hasCompletedOnboarding = true
        host.preferencesWindow(didChange: preferences)
    }
}
