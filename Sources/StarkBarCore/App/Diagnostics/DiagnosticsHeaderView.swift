import AppKit

@MainActor
final class DiagnosticsHeaderView: NSView {
    private let badge = StatusBadgeView()
    private let headlineLabel = NSTextField(labelWithString: "")
    private let detailLabel = PreferencesStyle.detailLabel()
    private let activityLabel = NSTextField(labelWithString: "")
    private let previewStack = NSStackView()
    private(set) var cells: [MascotKind: PreviewAgentCell] = [:]
    private var tint = DiagnosticsStyle.Colors.tint(for: .unknown)
    private(set) var status: DiagnosticsViewModel.Status = .unknown
    private var shown: Shown?

    private struct Shown: Equatable {
        var banner: DiagnosticsViewModel.Banner
        var activity: String
        var lanes: [AgentLane]
        var names: AgentNames
        var preferences: StarkBarPreferences
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        headlineLabel.font = PreferencesStyle.Typography.paneTitle
        headlineLabel.textColor = PreferencesStyle.Colors.text
        headlineLabel.lineBreakMode = .byTruncatingTail
        headlineLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        detailLabel.font = PreferencesStyle.Typography.paneSubtitle
        detailLabel.maximumNumberOfLines = 2
        detailLabel.isSelectable = true
        activityLabel.font = PreferencesStyle.Typography.caption
        activityLabel.textColor = PreferencesStyle.Colors.secondaryText
        activityLabel.lineBreakMode = .byTruncatingTail
        activityLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        badge.setAccessibilityElement(false)
        [headlineLabel, detailLabel, activityLabel].forEach { $0.setAccessibilityElement(false) }

        let text = NSStackView(views: [badge, headlineLabel, detailLabel, activityLabel])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = PreferencesStyle.Spacing.xs
        text.setCustomSpacing(PreferencesStyle.Spacing.s, after: badge)
        text.setCustomSpacing(PreferencesStyle.Spacing.s, after: detailLabel)

        previewStack.orientation = .horizontal
        previewStack.alignment = .top
        previewStack.spacing = PreferencesStyle.Spacing.m
        previewStack.setContentHuggingPriority(.required, for: .horizontal)
        previewStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        for mascot in MascotKind.allCases {
            let cell = PreviewAgentCell(
                mascot: mascot,
                baseSide: DiagnosticsStyle.Metrics.previewSide,
                slotSide: DiagnosticsStyle.Metrics.previewSlot
            )
            cells[mascot] = cell
            previewStack.addArrangedSubview(cell)
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [text, spacer, previewStack])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = PreferencesStyle.Spacing.xl
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        let padding = DiagnosticsStyle.Metrics.bannerPadding
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: padding),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -padding),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding + PreferencesStyle.Spacing.xs),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding),
            detailLabel.widthAnchor.constraint(equalTo: text.widthAnchor)
        ])

        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var headline: String {
        headlineLabel.stringValue
    }

    var detail: String {
        detailLabel.stringValue
    }

    var badgeText: String {
        badge.text
    }

    var displayedOrder: [MascotKind] {
        previewStack.arrangedSubviews.compactMap { ($0 as? PreviewAgentCell)?.mascot }
    }

    func apply(_ content: DiagnosticsContent) {
        let next = Shown(
            banner: content.viewModel.banner,
            activity: content.activity,
            lanes: content.lanes,
            names: content.names,
            preferences: content.preferences
        )
        guard next != shown else {
            return
        }
        shown = next
        let banner = content.viewModel.banner
        status = banner.status
        tint = DiagnosticsStyle.Colors.tint(for: banner.status)
        badge.apply(level: banner.status.level, text: banner.status.title)
        headlineLabel.stringValue = banner.headline
        detailLabel.stringValue = banner.detail
        detailLabel.isHidden = banner.detail.isEmpty
        activityLabel.stringValue = content.activity

        reorder(to: content.preferences.orderedMascots)
        for mascot in MascotKind.allCases {
            let state = content.lanes.first { $0.mascot == mascot }?.state ?? .inactive
            cells[mascot]?.apply(preferences: content.preferences, state: state, stateTitle: Strings.AgentStates.title(state))
        }
        setAccessibilityLabel(Strings.Diagnostics.overviewLabel(
            status: banner.status.title, headline: banner.headline, detail: banner.detail
        ))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = PreferencesStyle.Radius.card + 2
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        PreferencesStyle.Colors.cardFill.setFill()
        path.fill()
        tint.withAlphaComponent(0.13).setFill()
        path.fill()
        tint.withAlphaComponent(0.55).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    private func reorder(to order: [MascotKind]) {
        guard displayedOrder != order else {
            return
        }
        previewStack.arrangedSubviews.forEach { previewStack.removeArrangedSubview($0) }
        order.compactMap { cells[$0] }.forEach { previewStack.addArrangedSubview($0) }
    }
}
