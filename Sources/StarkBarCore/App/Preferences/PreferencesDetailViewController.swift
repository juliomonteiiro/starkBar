import AppKit

@MainActor
final class PreferencesDetailViewController: NSViewController {
    let scrollView = NSScrollView()
    private(set) var current: PreferencesPaneViewController?

    override func loadView() {
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
        scrollView.setAccessibilityLabel(Strings.Panes.detailAccessibilityLabel)
        view = scrollView
    }

    func show(_ pane: PreferencesPaneViewController) {
        guard current !== pane else {
            return
        }
        if let current {
            current.view.removeFromSuperview()
            current.removeFromParent()
        }
        addChild(pane)
        let document = pane.view
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document
        let clip = scrollView.contentView
        NSLayoutConstraint.activate([
            document.topAnchor.constraint(equalTo: clip.topAnchor),
            document.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: clip.trailingAnchor)
        ])
        current = pane
        scrollToTop()
    }

    func scrollToTop() {
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }
}
