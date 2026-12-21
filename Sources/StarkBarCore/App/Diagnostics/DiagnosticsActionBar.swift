import AppKit

@MainActor
final class DiagnosticsActionBar: NSView {
    private static let feedbackDuration: TimeInterval = 4
    private static let feedbackMinimumWidth: CGFloat = 96

    let copyButton: NSButton
    let saveButton: NSButton
    let showButton: NSButton
    let previewHooksButton: NSButton
    let reinstallHooksButton: NSButton
    let refreshButton: NSButton
    private let feedbackLabel = NSTextField(labelWithString: "")
    private let feedbackTask: DelayedTask
    private let primaryRow = NSStackView()
    private let secondaryRow = NSStackView()
    private var heightConstraint: NSLayoutConstraint!
    private var wideWidth: CGFloat = 0
    private(set) var isCompact = false

    init(target: AnyObject, time: TimeSource = .system) {
        copyButton = PreferencesStyle.button(Strings.Diagnostics.copyReport, target: target, action: #selector(DiagnosticsViewController.copyReport))
        saveButton = PreferencesStyle.button(Strings.Diagnostics.saveReport, target: target, action: #selector(DiagnosticsViewController.saveReport))
        showButton = PreferencesStyle.button(Strings.Diagnostics.showOnTouchBar, target: target, action: #selector(DiagnosticsViewController.showOnTouchBar))
        previewHooksButton = PreferencesStyle.button(
            Strings.Diagnostics.previewHooks, target: target, action: #selector(DiagnosticsViewController.previewHooks)
        )
        reinstallHooksButton = PreferencesStyle.button(
            Strings.Diagnostics.reinstallHooks, target: target, action: #selector(DiagnosticsViewController.reinstallHooks)
        )
        refreshButton = PreferencesStyle.button(Strings.Diagnostics.refresh, target: target, action: #selector(DiagnosticsViewController.refresh))
        feedbackTask = DelayedTask(time: time)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        refreshButton.keyEquivalent = "r"
        refreshButton.keyEquivalentModifierMask = .command

        feedbackLabel.font = PreferencesStyle.Typography.caption
        feedbackLabel.textColor = PreferencesStyle.Colors.secondaryText
        feedbackLabel.lineBreakMode = .byTruncatingMiddle
        feedbackLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        feedbackLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        feedbackLabel.alignment = .right
        feedbackLabel.setAccessibilityElement(false)

        for row in [primaryRow, secondaryRow] {
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = PreferencesStyle.Spacing.s
        }
        let stack = NSStackView(views: [primaryRow, secondaryRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = PreferencesStyle.Spacing.s
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        primaryRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        heightConstraint = heightAnchor.constraint(equalToConstant: DiagnosticsStyle.Metrics.actionBarHeight)
        arrange(compact: false)
        wideWidth = primaryRow.fittingSize.width + 2 * DiagnosticsStyle.Metrics.contentInset + Self.feedbackMinimumWidth

        let divider = PreferencesDividerView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(divider)

        NSLayoutConstraint.activate([
            heightConstraint,
            divider.topAnchor.constraint(equalTo: topAnchor),
            divider.leadingAnchor.constraint(equalTo: leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: DiagnosticsStyle.Metrics.contentInset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -DiagnosticsStyle.Metrics.contentInset)
        ])

        setReportActionsEnabled(false)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let compact = newSize.width > 0 && newSize.width < wideWidth
        if compact != isCompact {
            arrange(compact: compact)
        }
    }

    private func arrange(compact: Bool) {
        isCompact = compact
        for view in primaryRow.arrangedSubviews + secondaryRow.arrangedSubviews {
            view.removeFromSuperview()
        }
        let hooks = [previewHooksButton, reinstallHooksButton]
        let leading = [copyButton, saveButton, showButton]
        if compact {
            leading.forEach(primaryRow.addArrangedSubview)
            [feedbackLabel, refreshButton].forEach(primaryRow.addArrangedSubview)
            hooks.forEach(secondaryRow.addArrangedSubview)
        } else {
            (leading + hooks + [feedbackLabel, refreshButton]).forEach(primaryRow.addArrangedSubview)
        }
        secondaryRow.isHidden = !compact
        heightConstraint.constant = compact ? DiagnosticsStyle.Metrics.compactActionBarHeight : DiagnosticsStyle.Metrics.actionBarHeight
    }

    var feedbackText: String {
        feedbackLabel.stringValue
    }

    func setReportActionsEnabled(_ enabled: Bool) {
        copyButton.isEnabled = enabled
        saveButton.isEnabled = enabled
    }

    func showFeedback(_ text: String) {
        feedbackLabel.stringValue = text
        feedbackLabel.toolTip = text
        if let window {
            NSAccessibility.post(
                element: window,
                notification: .announcementRequested,
                userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.low.rawValue]
            )
        }
        feedbackTask.schedule(after: Self.feedbackDuration) { [weak self] in
            self?.feedbackLabel.stringValue = ""
            self?.feedbackLabel.toolTip = nil
        }
    }
}
