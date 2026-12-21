import AppKit

@MainActor
final class AppearancePreferencesViewController: PreferencesPaneViewController {
    private static let glowSnap = 0.03

    private lazy var glowControl = makeSlider(
        range: AppearancePreferences.Limits.glowIntensity,
        label: Strings.Appearance.glowTitle
    ) { [weak self] value in
        let snapped = abs(value - AppearancePreferences.Defaults.glowIntensity) < Self.glowSnap
            ? AppearancePreferences.Defaults.glowIntensity
            : value
        self?.commit { $0.appearance.glowIntensity = snapped }
    }

    private lazy var scaleControl = makeSlider(
        range: AppearancePreferences.Limits.hologramScale,
        label: Strings.Appearance.sizeTitle
    ) { [weak self] value in
        self?.commit { $0.appearance.hologramScale = value }
    }

    private var orderRows: [PreferencesRowView] = []
    private var orderBadges: [AgentBadgeView] = []
    private var upButtons: [NSButton] = []
    private var downButtons: [NSButton] = []

    convenience init(host: PreferencesHost, previewScenarios: PreviewScenarioStore) {
        self.init(pane: .appearance, host: host, previewScenarios: previewScenarios)
    }

    override var showsPreview: Bool {
        true
    }

    override func makeSections() -> [NSView] {
        let look = PreferencesSectionView(
            header: Strings.Appearance.lookSection,
            rows: [
                PreferencesRowView(title: Strings.Appearance.glowTitle, detail: Strings.Appearance.glowDetail, trailing: glowControl),
                PreferencesRowView(title: Strings.Appearance.sizeTitle, detail: Strings.Appearance.sizeDetail, trailing: scaleControl)
            ]
        )
        let order = PreferencesSectionView(
            header: Strings.Appearance.orderSection,
            rows: MascotKind.allCases.indices.map(makeOrderRow),
            footer: Strings.Appearance.orderFooter
        )
        return [look, order]
    }

    override func reload() {
        guard let preferences = host?.currentPreferences else {
            return
        }
        glowControl.update(value: preferences.appearance.glowIntensity)
        scaleControl.update(value: preferences.appearance.hologramScale)
        let order = preferences.orderedMascots
        for (position, mascot) in order.enumerated() where orderRows.indices.contains(position) {
            let name = preferences.displayName(for: mascot)
            orderRows[position].setTitle(name)
            orderRows[position].setDetail(Strings.Appearance.orderDetail(position: position + 1, source: AgentCatalog.productName(for: mascot.source)))
            orderBadges[position].apply(tint: preferences[agent: mascot].accentColor.map(PreviewAgentCell.color(for:))
                ?? MascotPalette.satellite(for: mascot))
            upButtons[position].isEnabled = position > 0
            downButtons[position].isEnabled = position < order.count - 1
            upButtons[position].setAccessibilityLabel(Strings.Appearance.moveUp(agent: name))
            downButtons[position].setAccessibilityLabel(Strings.Appearance.moveDown(agent: name))
        }
    }

    func moveAgent(at position: Int, by offset: Int) {
        commit { preferences in
            var order = preferences.appearance.agentOrder
            let target = position + offset
            guard order.indices.contains(position), order.indices.contains(target) else {
                return
            }
            order.swapAt(position, target)
            preferences.appearance.agentOrder = order
        }
    }

    func orderButtons(at position: Int) -> (up: NSButton, down: NSButton)? {
        guard upButtons.indices.contains(position) else {
            return nil
        }
        return (upButtons[position], downButtons[position])
    }

    private func makeSlider(
        range: ClosedRange<Double>,
        label: String,
        onChange: @escaping (Double) -> Void
    ) -> SliderControl {
        let control = SliderControl(range: range, accessibilityLabel: label) { Strings.percent($0) }
        control.onChange = onChange
        return control
    }

    private func makeOrderRow(at position: Int) -> NSView {
        let badge = AgentBadgeView(tint: .secondaryLabelColor)
        let up = PreferencesStyle.iconButton(symbol: "chevron.up", accessibilityLabel: "", target: self, action: #selector(orderUpTapped(_:)))
        let down = PreferencesStyle.iconButton(symbol: "chevron.down", accessibilityLabel: "", target: self, action: #selector(orderDownTapped(_:)))
        up.tag = position
        down.tag = position
        let row = PreferencesRowView(
            title: "",
            detail: "",
            leading: badge,
            trailing: PreferencesStyle.controlStack([up, down], spacing: PreferencesStyle.Spacing.xs)
        )
        orderRows.append(row)
        orderBadges.append(badge)
        upButtons.append(up)
        downButtons.append(down)
        return row
    }

    @objc private func orderUpTapped(_ sender: NSButton) {
        moveAgent(at: sender.tag, by: -1)
    }

    @objc private func orderDownTapped(_ sender: NSButton) {
        moveAgent(at: sender.tag, by: 1)
    }
}
