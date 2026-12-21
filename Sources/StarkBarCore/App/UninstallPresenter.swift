import AppKit

@MainActor
final class UninstallPresenter {
    struct Decision: Equatable {
        var keepPreferences: Bool
    }

    struct Farewell: Equatable {
        var title: String
        var message: String
        var offersFinder: Bool
    }

    typealias Confirmation = @MainActor (_ message: String) -> Decision?
    typealias FarewellHandler = @MainActor (Farewell) -> Bool
    typealias Failure = @MainActor (_ title: String, _ message: String) -> Void

    private let service: UninstallService
    private let bundleURL: URL
    private let confirm: Confirmation
    private let farewell: FarewellHandler
    private let fail: Failure
    private let reveal: @MainActor (URL) -> Void
    private let terminate: @MainActor () -> Void

    init(
        service: UninstallService,
        bundleURL: URL = Bundle.main.bundleURL,
        confirm: @escaping Confirmation = UninstallPresenter.confirmWithAlert,
        farewell: @escaping FarewellHandler = UninstallPresenter.farewellWithAlert,
        fail: @escaping Failure = { AlertPresenter.inform(title: $0, message: $1) },
        reveal: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) },
        terminate: @escaping @MainActor () -> Void = { NSApp.terminate(nil) }
    ) {
        self.service = service
        self.bundleURL = bundleURL
        self.confirm = confirm
        self.farewell = farewell
        self.fail = fail
        self.reveal = reveal
        self.terminate = terminate
    }

    func start() {
        let products = AgentCatalog.hookSources.map { AgentCatalog.productName(for: $0) }
        let backupPath = service.backupDirectory.path
        guard let decision = confirm(Strings.Uninstall.confirmMessage(products: products, backupPath: backupPath)) else {
            return
        }
        let outcome = service.run(keepPreferences: decision.keepPreferences)
        guard outcome.completed else {
            fail(Strings.Uninstall.failureTitle, Strings.Uninstall.failureMessage(outcome.hookFailures))
            return
        }
        let showFinder = farewell(Farewell(
            title: outcome.warnings.isEmpty ? Strings.Uninstall.doneTitle : Strings.Uninstall.doneWarningsTitle,
            message: Strings.Uninstall.doneMessage(outcome, backupPath: backupPath),
            offersFinder: bundleURL.pathExtension == "app"
        ))
        if showFinder {
            reveal(bundleURL)
        }
        terminate()
    }

    func finalize() {
        service.finalizeErasure()
    }

    private static func confirmWithAlert(message: String) -> Decision? {
        AppActivation.bringToFront()
        let alert = NSAlert()
        alert.messageText = Strings.Uninstall.confirmTitle
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: Strings.Uninstall.confirmAction)
        alert.addButton(withTitle: Strings.cancel)
        let keep = NSButton(checkboxWithTitle: Strings.Uninstall.keepPreferences, target: nil, action: nil)
        keep.state = .off
        keep.sizeToFit()
        alert.accessoryView = keep
        guard alert.runModal() == .alertFirstButtonReturn else {
            return nil
        }
        return Decision(keepPreferences: keep.state == .on)
    }

    private static func farewellWithAlert(_ farewell: Farewell) -> Bool {
        let alert = NSAlert()
        alert.messageText = farewell.title
        alert.informativeText = farewell.message
        alert.addButton(withTitle: Strings.Uninstall.quit)
        if farewell.offersFinder {
            alert.addButton(withTitle: Strings.Uninstall.showInFinder)
        }
        return alert.runModal() == .alertSecondButtonReturn
    }
}
