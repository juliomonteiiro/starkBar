import AppKit

@MainActor
final class DiagnosticWindowController: NSWindowController {
    let contentController: DiagnosticsViewController

    weak var actionDelegate: DiagnosticWindowDelegate? {
        didSet {
            contentController.actionDelegate = actionDelegate
        }
    }

    convenience init() {
        self.init(contentController: DiagnosticsViewController())
    }

    init(contentController: DiagnosticsViewController) {
        self.contentController = contentController
        let window = NSWindow(contentViewController: contentController)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = Strings.Diagnostics.windowTitle
        window.setContentSize(DiagnosticsStyle.Metrics.windowSize)
        window.contentMinSize = DiagnosticsStyle.Metrics.windowMinimumSize
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = DiagnosticsStyle.Colors.hudBackground
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var isShowingOnScreen: Bool {
        guard let window else {
            return false
        }
        return window.isVisible && !window.isMiniaturized
    }

    var reportText: String {
        contentController.reportText
    }

    func update(_ content: DiagnosticsContent) {
        contentController.apply(content)
    }

    func updateEvents(_ events: [RecentEvent], names: AgentNames) {
        contentController.applyEvents(events, names: names)
    }

    func showFeedback(_ text: String) {
        contentController.showFeedback(text)
    }
}
