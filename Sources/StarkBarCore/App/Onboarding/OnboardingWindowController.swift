import AppKit

@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    static let screenMargin: CGFloat = 24

    let contentController: OnboardingViewController
    private let visibleHeightProvider: @MainActor (NSWindow?) -> CGFloat

    init(
        viewModel: OnboardingViewModel,
        visibleHeightProvider: @escaping @MainActor (NSWindow?) -> CGFloat = OnboardingWindowController.screenVisibleHeight
    ) {
        self.visibleHeightProvider = visibleHeightProvider
        contentController = OnboardingViewController(viewModel: viewModel)
        let window = NSWindow(contentViewController: contentController)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.title = Strings.Onboarding.windowTitle
        window.isReleasedWhenClosed = false
        super.init(window: window)
        resize(toContentHeight: contentController.preferredContentHeight)
        window.delegate = self
        contentController.onContentHeightChange = { [weak self] height in
            self?.resize(toContentHeight: height)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var viewModel: OnboardingViewModel {
        contentController.viewModel
    }

    func present() {
        resize(toContentHeight: contentController.preferredContentHeight)
        window?.center()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        AppActivation.bringToFront()
        Task { [viewModel] in
            await viewModel.refresh()
        }
    }

    static func screenVisibleHeight(for window: NSWindow?) -> CGFloat {
        (window?.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 800
    }

    func limitedContentHeight(_ height: CGFloat) -> CGFloat {
        guard let window else {
            return height
        }
        let available = max(visibleHeightProvider(window) - Self.screenMargin, 240)
        let frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: OnboardingViewController.Layout.width, height: height))
        guard frame.height > available else {
            return height
        }
        return window.contentRect(forFrameRect: NSRect(x: 0, y: 0, width: frame.width, height: available)).height
    }

    private func resize(toContentHeight height: CGFloat) {
        guard let window else {
            return
        }
        let current = window.frame
        var target = window.frameRect(forContentRect: NSRect(
            x: 0,
            y: 0,
            width: OnboardingViewController.Layout.width,
            height: limitedContentHeight(height)
        ))
        target.origin = NSPoint(x: current.minX, y: current.maxY - target.height)
        window.setFrame(target, display: true, animate: false)
    }

    func windowWillClose(_ notification: Notification) {
        viewModel.finish()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        viewModel.refreshHooks()
    }
}
