import Foundation

@MainActor
final class AppFocusService {
    enum Outcome: Equatable, Sendable {
        case noAppConfigured
        case invalidBundleIdentifier
        case activated
        case launching
        case notRunning
        case notInstalled
        case activationFailed
    }

    private let workspace: WorkspaceControlling

    init(workspace: WorkspaceControlling = SystemWorkspace()) {
        self.workspace = workspace
    }

    @discardableResult
    func focus(bundleIdentifier: String?, launchIfClosed: Bool) -> Outcome {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else {
            return .noAppConfigured
        }
        guard PreferencesValidation.isValidBundleIdentifier(bundleIdentifier) else {
            Logger.warning("Toque ignorado: identificador de app inválido.")
            return .invalidBundleIdentifier
        }
        switch workspace.activateRunningApplication(bundleIdentifier: bundleIdentifier) {
        case .activated:
            return .activated
        case .failed:
            return open(bundleIdentifier: bundleIdentifier, failure: .activationFailed, success: .activated)
        case .notRunning:
            guard launchIfClosed else {
                return .notRunning
            }
            return open(bundleIdentifier: bundleIdentifier, failure: .notInstalled, success: .launching)
        }
    }

    private func open(bundleIdentifier: String, failure: Outcome, success: Outcome) -> Outcome {
        guard let url = workspace.applicationURL(forBundleIdentifier: bundleIdentifier) else {
            Logger.warning("Toque: app \(bundleIdentifier) não encontrado.")
            return failure
        }
        workspace.openApplication(at: url) { error in
            if let error {
                Logger.warning("Toque: não foi possível abrir \(bundleIdentifier): \(error.localizedDescription)")
            }
        }
        return success
    }
}
