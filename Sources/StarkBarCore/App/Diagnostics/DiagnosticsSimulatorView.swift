import AppKit

@MainActor
final class DiagnosticsSimulatorView: NSView {
    static let states: [AssistantState] = [.idle, .thinking, .working, .waiting, .completed, .error, .inactive]
    private static let buttonsPerRow = 4

    var onSimulate: ((AssistantState, MascotKind?) -> Void)?

    let targetControl = NSSegmentedControl(
        labels: MascotKind.allCases.map(\.displayName) + [Strings.Diagnostics.bothTargets],
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private(set) var stateButtons: [NSButton] = []
    private var shownNames: AgentNames?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        let detail = PreferencesStyle.detailLabel(Strings.Diagnostics.simulatorDetail)
        detail.setAccessibilityElement(false)

        targetControl.selectedSegment = MascotKind.allCases.count
        targetControl.segmentStyle = .rounded
        targetControl.setAccessibilityLabel(Strings.Diagnostics.simulatorTargetLabel)

        stateButtons = Self.states.map { state in
            let button = PreferencesStyle.button(Strings.AgentStates.title(state), target: self, action: #selector(simulate(_:)))
            button.controlSize = .small
            button.identifier = NSUserInterfaceItemIdentifier(state.rawValue)
            button.setAccessibilityLabel(Strings.Diagnostics.simulateLabel(state: Strings.AgentStates.title(state)))
            return button
        }

        var rows: [NSView] = []
        for start in stride(from: 0, to: stateButtons.count, by: Self.buttonsPerRow) {
            let row = NSStackView(views: Array(stateButtons[start..<min(start + Self.buttonsPerRow, stateButtons.count)]))
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = PreferencesStyle.Spacing.s
            rows.append(row)
        }

        let stack = NSStackView(views: [detail, targetControl] + rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = PreferencesStyle.Spacing.s
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        let horizontal = PreferencesStyle.Metrics.rowHorizontalPadding
        let vertical = DiagnosticsStyle.Metrics.rowVerticalPadding + PreferencesStyle.Spacing.xs
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: vertical),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -vertical),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontal),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontal),
            detail.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var selectedMascot: MascotKind? {
        let index = targetControl.selectedSegment
        return MascotKind.allCases.indices.contains(index) ? MascotKind.allCases[index] : nil
    }

    func apply(names: AgentNames) {
        guard names != shownNames else {
            return
        }
        shownNames = names
        for (index, mascot) in MascotKind.allCases.enumerated() {
            targetControl.setLabel(names.name(for: mascot), forSegment: index)
        }
    }

    func button(for state: AssistantState) -> NSButton? {
        stateButtons.first { $0.identifier?.rawValue == state.rawValue }
    }

    @objc private func simulate(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let state = AssistantState(rawValue: raw) else {
            return
        }
        onSimulate?(state, selectedMascot)
    }
}
