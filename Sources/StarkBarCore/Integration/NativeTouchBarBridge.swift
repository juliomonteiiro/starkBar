import AppKit
import Darwin
import Foundation

@MainActor
final class NativeTouchBarBridge: GlobalTouchBarPresenting {
    private static let reassertThrottle: TimeInterval = 0.18

    private let closeBox = SystemCloseBoxControl()
    private var presentedTouchBar: NSTouchBar?
    private var hasLoggedCloseBoxStatus = false
    private(set) var lastPresentAt = Date.distantPast
    private(set) var lastError: String?
    private(set) var isPresenting = false

    private(set) lazy var isAvailable: Bool = {
        let probe = PrivateAPIAvailability.probe()
        return probe.frameworkLoadable && probe.requiredSelectorsPresent
    }()

    var isOnScreen: Bool {
        isPresenting && (presentedTouchBar?.isVisible ?? false)
    }

    @discardableResult
    func present(_ touchBar: NSTouchBar) -> Bool {
        lastError = nil

        if isPresenting, presentedTouchBar === touchBar {
            return reassert()
        }
        if isPresenting {
            dismiss()
        }
        return presentAndRecord(touchBar)
    }

    @discardableResult
    func forcePresent(_ touchBar: NSTouchBar) -> Bool {
        lastError = nil
        if let stale = presentedTouchBar {
            dismissOnSystem(stale)
        }
        return presentAndRecord(touchBar)
    }

    @discardableResult
    func reassert() -> Bool {
        guard isPresenting, let presentedTouchBar else {
            return false
        }
        if presentedTouchBar.isVisible {
            return true
        }
        if Date().timeIntervalSince(lastPresentAt) < Self.reassertThrottle {
            return true
        }
        return presentAndRecord(presentedTouchBar)
    }

    func dismiss() {
        guard let presentedTouchBar else {
            isPresenting = false
            return
        }
        guard dismissOnSystem(presentedTouchBar) else {
            return
        }
        self.presentedTouchBar = nil
        isPresenting = false
        Logger.info("Touch Bar global dispensada.")
    }

    func dismissIfNeeded() {
        if isPresenting {
            dismiss()
        }
    }

    func presentDiagnosticBar() -> Bool {
        let identifier = NSTouchBarItem.Identifier("com.starkbar.app.global-probe")
        let label = NSTextField(labelWithString: "GLOBAL PROBE")
        label.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold)
        label.textColor = NSColor(calibratedRed: 1.0, green: 0.71, blue: 0.28, alpha: 1)

        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = label

        let touchBar = NSTouchBar()
        touchBar.templateItems = [item]
        touchBar.defaultItemIdentifiers = [identifier]
        return present(touchBar)
    }

    private func presentAndRecord(_ touchBar: NSTouchBar) -> Bool {
        guard presentOnSystem(touchBar) else {
            return false
        }
        logCloseBoxStatusOnce()
        presentedTouchBar = touchBar
        isPresenting = true
        lastPresentAt = Date()
        Logger.info("Touch Bar global apresentada.")
        return true
    }

    private func logCloseBoxStatusOnce() {
        guard !hasLoggedCloseBoxStatus else {
            return
        }
        hasLoggedCloseBoxStatus = true
        if !closeBox.isResolved {
            Logger.warning("DFRSystemModalShowsCloseBoxWhenFrontMost não encontrado; o botão de fechar do sistema depende do macOS.")
        } else if closeBox.isNoOp {
            Logger.warning("DFRSystemModalShowsCloseBoxWhenFrontMost é uma função vazia neste macOS; o botão de fechar depende do sistema e a recuperação automática da barra fica ativa.")
        }
    }

    @discardableResult
    private func dismissOnSystem(_ touchBar: NSTouchBar) -> Bool {
        let selector = NSSelectorFromString(PrivateTouchBarSelectors.dismiss)
        guard let method = class_getClassMethod(NSTouchBar.self, selector) else {
            lastError = "Não foi possível dispensar a Touch Bar modal."
            Logger.error(lastError ?? "dismiss failed")
            return false
        }

        typealias DismissFunction = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void
        let function = unsafeBitCast(method_getImplementation(method), to: DismissFunction.self)
        function(NSTouchBar.self, selector, touchBar)
        return true
    }

    private func presentOnSystem(_ touchBar: NSTouchBar) -> Bool {
        let placementSelector = NSSelectorFromString(PrivateTouchBarSelectors.presentWithPlacement)
        if let method = class_getClassMethod(NSTouchBar.self, placementSelector) {
            typealias PresentWithPlacement = @convention(c) (AnyClass, Selector, NSTouchBar, Int64, NSString?) -> Void
            let function = unsafeBitCast(method_getImplementation(method), to: PresentWithPlacement.self)
            function(NSTouchBar.self, placementSelector, touchBar, 0, nil)
            return true
        }

        let selector = NSSelectorFromString(PrivateTouchBarSelectors.present)
        guard let method = class_getClassMethod(NSTouchBar.self, selector) else {
            lastError = "Seletor privado de apresentação da Touch Bar indisponível."
            Logger.error(lastError ?? "private selector missing")
            return false
        }

        typealias Present = @convention(c) (AnyClass, Selector, NSTouchBar, NSString?) -> Void
        let function = unsafeBitCast(method_getImplementation(method), to: Present.self)
        function(NSTouchBar.self, selector, touchBar, nil)
        return true
    }
}
