import AppKit

@MainActor
final class HologramPreviewStrip: NSView {
    private static let baseSide: CGFloat = 76
    private static let slotSide: CGFloat = 84

    private let scenarios: PreviewScenarioStore
    private let cellStack = NSStackView()
    private let picker: NSSegmentedControl
    private(set) var cells: [MascotKind: PreviewAgentCell] = [:]
    private var lastPreferences = StarkBarPreferences.standard

    init(scenarios: PreviewScenarioStore) {
        self.scenarios = scenarios
        picker = NSSegmentedControl(
            labels: PreviewScenario.allCases.map(\.title),
            trackingMode: .selectOne,
            target: nil,
            action: nil
        )
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let caption = NSTextField(labelWithString: Strings.Preview.caption)
        caption.font = PreferencesStyle.Typography.caption
        caption.textColor = PreferencesStyle.Colors.secondaryText

        cellStack.orientation = .horizontal
        cellStack.alignment = .top
        cellStack.distribution = .fillEqually
        cellStack.spacing = PreferencesStyle.Spacing.l
        for mascot in MascotKind.allCases {
            let cell = PreviewAgentCell(mascot: mascot, baseSide: Self.baseSide, slotSide: Self.slotSide)
            cells[mascot] = cell
            cellStack.addArrangedSubview(cell)
        }

        picker.target = self
        picker.action = #selector(scenarioPicked)
        picker.segmentStyle = .rounded
        picker.setAccessibilityLabel(Strings.Preview.pickerLabel)
        picker.selectedSegment = PreviewScenario.allCases.firstIndex(of: scenarios.scenario) ?? 0

        let content = NSStackView(views: [caption, cellStack, picker])
        content.orientation = .vertical
        content.alignment = .centerX
        content.spacing = PreferencesStyle.Spacing.m
        content.edgeInsets = NSEdgeInsets(
            top: PreferencesStyle.Spacing.m,
            left: PreferencesStyle.Metrics.rowHorizontalPadding,
            bottom: PreferencesStyle.Spacing.l,
            right: PreferencesStyle.Metrics.rowHorizontalPadding
        )
        caption.setContentHuggingPriority(.required, for: .vertical)

        let card = PreferencesGroupView(rows: [content])
        addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            caption.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: PreferencesStyle.Metrics.rowHorizontalPadding),
            cellStack.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -PreferencesStyle.Metrics.rowHorizontalPadding * 2)
        ])
        setAccessibilityElement(false)
        scenarios.observe(self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var displayedOrder: [MascotKind] {
        cellStack.arrangedSubviews.compactMap { ($0 as? PreviewAgentCell)?.mascot }
    }

    var selectedScenario: PreviewScenario {
        scenarios.scenario
    }

    func apply(_ preferences: StarkBarPreferences) {
        lastPreferences = preferences
        reorder(to: preferences.orderedMascots)
        cells.values.forEach { $0.apply(preferences: preferences, scenario: scenarios.scenario) }
    }

    func scenarioDidChange() {
        picker.selectedSegment = PreviewScenario.allCases.firstIndex(of: scenarios.scenario) ?? 0
        apply(lastPreferences)
    }

    func select(_ scenario: PreviewScenario) {
        scenarios.scenario = scenario
    }

    @objc private func scenarioPicked() {
        guard PreviewScenario.allCases.indices.contains(picker.selectedSegment) else {
            return
        }
        select(PreviewScenario.allCases[picker.selectedSegment])
    }

    private func reorder(to order: [MascotKind]) {
        guard displayedOrder != order else {
            return
        }
        cellStack.arrangedSubviews.forEach { cellStack.removeArrangedSubview($0) }
        order.compactMap { cells[$0] }.forEach { cellStack.addArrangedSubview($0) }
    }
}

@MainActor
final class PreviewAgentCell: NSStackView {
    private static let nameRoom: CGFloat = 16

    let mascot: MascotKind
    let hologram: HologramView
    private let baseSide: CGFloat
    private let sideConstraints: [NSLayoutConstraint]
    private let dot = AccentDotView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let captionLabel = NSTextField(labelWithString: "")

    init(mascot: MascotKind, baseSide: CGFloat, slotSide: CGFloat) {
        self.mascot = mascot
        self.baseSide = baseSide
        hologram = mascot.makeHologramView()
        hologram.translatesAutoresizingMaskIntoConstraints = false
        let widthConstraint = hologram.widthAnchor.constraint(equalToConstant: baseSide)
        let heightConstraint = hologram.heightAnchor.constraint(equalToConstant: baseSide)
        sideConstraints = [widthConstraint, heightConstraint]
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .centerX
        spacing = PreferencesStyle.Spacing.xs

        let slot = NSView()
        slot.translatesAutoresizingMaskIntoConstraints = false
        slot.addSubview(hologram)
        NSLayoutConstraint.activate([
            slot.widthAnchor.constraint(equalToConstant: slotSide),
            slot.heightAnchor.constraint(equalToConstant: slotSide),
            hologram.centerXAnchor.constraint(equalTo: slot.centerXAnchor),
            hologram.centerYAnchor.constraint(equalTo: slot.centerYAnchor),
            widthConstraint,
            heightConstraint
        ])

        nameLabel.font = PreferencesStyle.Typography.sectionHeader
        nameLabel.textColor = PreferencesStyle.Colors.text
        nameLabel.lineBreakMode = .byTruncatingTail
        captionLabel.font = PreferencesStyle.Typography.rowDetail
        captionLabel.textColor = PreferencesStyle.Colors.secondaryText

        let nameRow = NSStackView(views: [dot, nameLabel])
        nameRow.orientation = .horizontal
        nameRow.alignment = .centerY
        nameRow.spacing = PreferencesStyle.Spacing.xs + 2

        addArrangedSubview(slot)
        addArrangedSubview(nameRow)
        addArrangedSubview(captionLabel)
        setCustomSpacing(PreferencesStyle.Spacing.s, after: slot)
        widthAnchor.constraint(greaterThanOrEqualToConstant: slotSide + Self.nameRoom).isActive = true
        setAccessibilityElement(false)
        hologram.setPresented(true, animated: false)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var displayedName: String {
        nameLabel.stringValue
    }

    var captionText: String {
        captionLabel.stringValue
    }

    var hologramSide: CGFloat {
        sideConstraints[0].constant
    }

    func apply(preferences: StarkBarPreferences, scenario: PreviewScenario) {
        apply(preferences: preferences, state: scenario.state, stateTitle: scenario.title)
    }

    func apply(preferences: StarkBarPreferences, state: AssistantState, stateTitle: String) {
        let enabled = preferences.isEnabled(mascot)
        let name = preferences.displayName(for: mascot)
        let reducesMotion = preferences.forcesReducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        let rests = state == .idle || state == .inactive
        hologram.apply(style: HologramStyle(preferences: preferences, mascot: mascot, restsWhenIdle: rests))
        hologram.apply(state: enabled ? state : .inactive, reducesMotion: reducesMotion)
        let side = baseSide * HologramMetrics.clampedScale(preferences.appearance.hologramScale)
        sideConstraints.forEach { $0.constant = side }
        hologram.alphaValue = enabled ? 1 : 0.45

        nameLabel.stringValue = name
        dot.color = preferences[agent: mascot].accentColor.map(Self.color(for:)) ?? MascotPalette.satellite(for: mascot)
        captionLabel.stringValue = enabled ? stateTitle : Strings.Preview.disabled
        hologram.setAccessibilityElement(true)
        hologram.setAccessibilityRole(.image)
        hologram.setAccessibilityLabel(Strings.Preview.hologramLabel(name: name, state: captionLabel.stringValue))
    }

    static func color(for accent: AccentColor) -> NSColor {
        NSColor(
            srgbRed: accent.redComponent,
            green: accent.greenComponent,
            blue: accent.blueComponent,
            alpha: 1
        )
    }
}

@MainActor
final class AccentDotView: NSView {
    private static let side: CGFloat = 9

    var color: NSColor = .clear {
        didSet { needsDisplay = true }
    }

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: Self.side).isActive = true
        heightAnchor.constraint(equalToConstant: Self.side).isActive = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }
}
