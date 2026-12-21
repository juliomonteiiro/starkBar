import AppKit

@MainActor
final class LaunchOptionsApplier {
    static let globalProbeDuration: TimeInterval = 4

    private let configuration: AppConfiguration
    private let probeDismissal = DelayedTask()

    init(configuration: AppConfiguration) {
        self.configuration = configuration
    }

    static func appearance(named name: String?) -> NSAppearance? {
        switch name {
        case "dark":
            return NSAppearance(named: .darkAqua)
        case "light":
            return NSAppearance(named: .aqua)
        default:
            return nil
        }
    }

    static func pane(named name: String?) -> PreferencesPane? {
        name.flatMap(PreferencesPane.init(rawValue:))
    }

    func apply(bridge: GlobalTouchBarPresenting, presentPreferences: (PreferencesPane?) -> Void) {
        if configuration.runGlobalPresentationProbe {
            runGlobalProbe(bridge)
        }
        if let appearance = Self.appearance(named: configuration.forcedAppearanceName) {
            NSApp.appearance = appearance
        }
        if configuration.showPreferences {
            presentPreferences(Self.pane(named: configuration.preferencesPaneName))
        }
    }

    private func runGlobalProbe(_ bridge: GlobalTouchBarPresenting) {
        Logger.warning("Flag --probe-global-touchbar ativada. Executando apresentação experimental.")
        guard bridge.presentDiagnosticBar() else {
            Logger.error(bridge.lastError ?? "Falha na sonda global.")
            return
        }
        probeDismissal.schedule(after: Self.globalProbeDuration) {
            bridge.dismiss()
        }
    }
}
