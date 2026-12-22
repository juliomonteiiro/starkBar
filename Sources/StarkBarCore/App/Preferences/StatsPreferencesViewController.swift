import AppKit

@MainActor
final class StatsPreferencesViewController: PreferencesPaneViewController {
    enum ThresholdBound: String {
        case attention
        case critical
    }

    private lazy var masterSwitch = PreferencesStyle.switchControl(
        accessibilityLabel: Strings.Stats.Pane.masterTitle,
        target: self,
        action: #selector(masterToggled(_:))
    )
    private lazy var labelsSwitch = PreferencesStyle.switchControl(
        accessibilityLabel: Strings.Stats.Pane.labelsTitle,
        target: self,
        action: #selector(labelsToggled(_:))
    )
    private lazy var compactSwitch = PreferencesStyle.switchControl(
        accessibilityLabel: Strings.Stats.Pane.compactTitle,
        target: self,
        action: #selector(compactToggled(_:))
    )
    private lazy var stylePopUp = PreferencesStyle.popUp(
        titles: StatsStyle.allCases.map(Strings.Stats.styleName),
        accessibilityLabel: Strings.Stats.Pane.styleTitle,
        target: self,
        action: #selector(styleChanged(_:))
    )
    private lazy var intervalPopUp = PreferencesStyle.popUp(
        titles: StatsRefreshInterval.allCases.map { Strings.Stats.intervalValue(seconds: $0.rawValue) },
        accessibilityLabel: Strings.Stats.Pane.intervalTitle,
        target: self,
        action: #selector(intervalChanged(_:))
    )
    private lazy var temperaturePopUp = PreferencesStyle.popUp(
        titles: TemperatureUnit.allCases.map(Strings.Stats.temperatureUnitName),
        accessibilityLabel: Strings.Stats.Pane.temperatureTitle,
        target: self,
        action: #selector(temperatureUnitChanged(_:))
    )
    private let livePreview = StatsLivePreviewView()
    private var surfacesRow: PreferencesRowView?
    private var metricRows: [PreferencesRowView] = []
    private var metricToggles: [NSButton] = []
    private var upButtons: [NSButton] = []
    private var downButtons: [NSButton] = []
    private var dependentRows: [PreferencesRowView] = []
    private var thresholdRows: [SystemMetric: PreferencesRowView] = [:]
    private var thresholdFields: [String: NSTextField] = [:]
    private var observation: MetricsObservation?
    private(set) var isPreviewActive = false

    convenience init(host: PreferencesHost, previewScenarios: PreviewScenarioStore) {
        self.init(pane: .stats, host: host, previewScenarios: previewScenarios)
    }

    var previewForTesting: StatsLivePreviewView {
        livePreview
    }

    var surfacesRowForTesting: PreferencesRowView? {
        surfacesRow
    }

    var masterSwitchForTesting: NSSwitch {
        masterSwitch
    }

    var isObservingMetrics: Bool {
        observation?.isActive == true
    }

    func metricRowForTesting(at position: Int) -> PreferencesRowView? {
        metricRows.indices.contains(position) ? metricRows[position] : nil
    }

    func metricToggleForTesting(at position: Int) -> NSButton? {
        metricToggles.indices.contains(position) ? metricToggles[position] : nil
    }

    func orderButtons(at position: Int) -> (up: NSButton, down: NSButton)? {
        guard upButtons.indices.contains(position) else {
            return nil
        }
        return (upButtons[position], downButtons[position])
    }

    func popUpForTesting(_ name: String) -> NSPopUpButton? {
        switch name {
        case "style":
            return stylePopUp
        case "interval":
            return intervalPopUp
        case "temperature":
            return temperaturePopUp
        default:
            return nil
        }
    }

    func switchForTesting(_ name: String) -> NSSwitch? {
        switch name {
        case "master":
            return masterSwitch
        case "labels":
            return labelsSwitch
        case "compact":
            return compactSwitch
        default:
            return nil
        }
    }

    func thresholdFieldForTesting(_ metric: SystemMetric, _ bound: ThresholdBound) -> NSTextField? {
        thresholdFields[Self.fieldKey(metric, bound)]
    }

    func thresholdRowForTesting(_ metric: SystemMetric) -> PreferencesRowView? {
        thresholdRows[metric]
    }

    override func makeSections() -> [NSView] {
        let general = PreferencesSectionView(
            header: Strings.Stats.Pane.generalSection,
            rows: [
                PreferencesRowView(title: Strings.Stats.Pane.masterTitle, detail: Strings.Stats.Pane.masterDetail, trailing: masterSwitch),
                makeSurfacesRow()
            ]
        )
        return [
            PreferencesSectionView(header: Strings.Stats.Pane.previewSection, rows: [livePreview], footer: Strings.Stats.Pane.previewCaption),
            general,
            PreferencesSectionView(
                header: Strings.Stats.Pane.metricsSection,
                rows: SystemMetric.defaultOrder.indices.map(makeMetricRow),
                footer: Strings.Stats.Pane.metricsFooter
            ),
            makeStyleSection(),
            makeThresholdsSection()
        ]
    }

    override func reload() {
        guard let host else {
            return
        }
        let preferences = host.currentPreferences
        let stats = preferences.stats
        livePreview.apply(preferences: preferences)
        livePreview.apply(snapshot: host.metricsSnapshot)
        masterSwitch.state = stats.isEnabled ? .on : .off
        stylePopUp.selectItem(at: StatsStyle.allCases.firstIndex(of: stats.style) ?? 0)
        intervalPopUp.selectItem(at: StatsRefreshInterval.allCases.firstIndex(of: stats.refreshSeconds) ?? 0)
        temperaturePopUp.selectItem(at: TemperatureUnit.allCases.firstIndex(of: stats.temperatureUnit) ?? 0)
        labelsSwitch.state = stats.showsLabels ? .on : .off
        compactSwitch.state = stats.compactAutomatically ? .on : .off
        dependentRows.forEach { $0.setEnabled(stats.isEnabled) }
        reloadThresholds(from: stats)
        reloadLiveContent()
    }

    override func paneActivityDidChange(isActive: Bool) {
        guard isActive != isPreviewActive else {
            return
        }
        isPreviewActive = isActive
        guard let host else {
            return
        }
        if isActive {
            host.setMetricsVisible(true, forSurface: StatsSurfaceID.preferencesPreview)
            observation = host.observeMetrics { [weak self] snapshot in
                self?.receive(snapshot: snapshot)
            }
            if isViewLoaded {
                reloadLiveContent()
            }
        } else {
            observation?.cancel()
            observation = nil
            host.setMetricsVisible(false, forSurface: StatsSurfaceID.preferencesPreview)
        }
    }

    func moveMetric(at position: Int, by offset: Int) {
        commit { $0.stats.moveMetric(at: position, by: offset) }
    }

    func receive(snapshot: MetricsSnapshot) {
        guard isViewLoaded else {
            return
        }
        livePreview.apply(snapshot: snapshot)
        reloadLiveContent(snapshot: snapshot)
    }

    private func reloadLiveContent(snapshot: MetricsSnapshot? = nil) {
        guard let host, isViewLoaded else {
            return
        }
        let stats = host.currentPreferences.stats
        let current = snapshot ?? host.metricsSnapshot
        reloadMetricRows(stats: stats, snapshot: current)
        reloadSurfacesRow(stats: stats, status: host.metricsStatus)
    }

    private func reloadMetricRows(stats: StatsPreferences, snapshot: MetricsSnapshot) {
        for (position, selection) in stats.metrics.enumerated() where metricRows.indices.contains(position) {
            let name = selection.metric.displayName
            let row = metricRows[position]
            row.setTitle(name)
            let detail = Self.detail(for: selection, stats: stats, snapshot: snapshot)
            row.setDetail(detail.text, color: detail.isProblem ? PreferencesStyle.Colors.warningText : PreferencesStyle.Colors.secondaryText)
            let toggle = metricToggles[position]
            toggle.state = selection.isOn ? .on : .off
            toggle.isEnabled = stats.isEnabled
            toggle.setAccessibilityLabel(Strings.Stats.Pane.toggleLabel(metric: name))
            toggle.tag = position
            upButtons[position].isEnabled = position > 0
            downButtons[position].isEnabled = position < stats.metrics.count - 1
            upButtons[position].setAccessibilityLabel(Strings.Stats.Pane.moveUp(metric: name))
            downButtons[position].setAccessibilityLabel(Strings.Stats.Pane.moveDown(metric: name))
        }
    }

    static func detail(
        for selection: MetricSelection,
        stats: StatsPreferences,
        snapshot: MetricsSnapshot
    ) -> (text: String, isProblem: Bool) {
        guard selection.isOn else {
            return (Strings.Stats.Pane.metricOff, false)
        }
        guard stats.isEnabled else {
            return (Strings.Stats.Pane.metricStatsOff, false)
        }
        let reading = snapshot.reading(for: selection.metric)
        if reading.isAvailable {
            let value = StatsReadout.valueText(for: reading, temperatureUnit: stats.temperatureUnit)
            return (Strings.Stats.Pane.reading(value), false)
        }
        switch reading.unavailableReason {
        case .some(.notYetSampled), .some(.disabled), .none:
            return (Strings.Stats.Pane.metricWaiting, false)
        case let .some(reason):
            return (Strings.Stats.Pane.unavailable(reason.message), true)
        }
    }

    private func reloadSurfacesRow(stats: StatsPreferences, status: MetricsRuntimeStatus) {
        guard let surfacesRow else {
            return
        }
        if !stats.isEnabled {
            surfacesRow.setDetail(Strings.Stats.Pane.warningDisabled, color: PreferencesStyle.Colors.warningText)
        } else if stats.enabledMetrics.isEmpty {
            surfacesRow.setDetail(Strings.Stats.Pane.warningNoMetrics, color: PreferencesStyle.Colors.warningText)
        } else if status.presentedSurfaces.isEmpty {
            surfacesRow.setDetail(Strings.Stats.Pane.surfacesNone)
        } else {
            surfacesRow.setDetail(Strings.Stats.surfaceList(status.presentedSurfaces))
        }
    }

    private func reloadThresholds(from stats: StatsPreferences) {
        let policy = stats.thresholdPolicy
        for metric in SystemMetric.defaultOrder where metric.hasThresholds {
            guard let thresholds = policy.thresholds(for: metric) else {
                continue
            }
            thresholdFields[Self.fieldKey(metric, .attention)]?.stringValue = Strings.number(thresholds.attention)
            thresholdFields[Self.fieldKey(metric, .critical)]?.stringValue = Strings.number(thresholds.critical)
        }
    }

    private func makeSurfacesRow() -> PreferencesRowView {
        let row = PreferencesRowView(title: Strings.Stats.Pane.surfacesTitle, detail: Strings.Stats.Pane.surfacesDetail, reservesDetail: true)
        surfacesRow = row
        return row
    }

    private func makeMetricRow(at position: Int) -> NSView {
        let toggle = NSButton(checkboxWithTitle: "", target: self, action: #selector(metricToggled(_:)))
        toggle.tag = position
        let up = PreferencesStyle.iconButton(symbol: "chevron.up", accessibilityLabel: "", target: self, action: #selector(moveUpTapped(_:)))
        let down = PreferencesStyle.iconButton(symbol: "chevron.down", accessibilityLabel: "", target: self, action: #selector(moveDownTapped(_:)))
        up.tag = position
        down.tag = position
        let row = PreferencesRowView(
            title: "",
            detail: "",
            leading: toggle,
            trailing: PreferencesStyle.controlStack([up, down], spacing: PreferencesStyle.Spacing.xs)
        )
        metricRows.append(row)
        metricToggles.append(toggle)
        upButtons.append(up)
        downButtons.append(down)
        return row
    }

    private func makeStyleSection() -> NSView {
        let styleRow = PreferencesRowView(title: Strings.Stats.Pane.styleTitle, detail: Strings.Stats.Pane.styleDetail, trailing: stylePopUp)
        let intervalRow = PreferencesRowView(title: Strings.Stats.Pane.intervalTitle, detail: Strings.Stats.Pane.intervalDetail, trailing: intervalPopUp)
        let temperatureRow = PreferencesRowView(
            title: Strings.Stats.Pane.temperatureTitle,
            detail: Strings.Stats.Pane.temperatureDetail,
            trailing: temperaturePopUp
        )
        let labelsRow = PreferencesRowView(title: Strings.Stats.Pane.labelsTitle, detail: Strings.Stats.Pane.labelsDetail, trailing: labelsSwitch)
        let compactRow = PreferencesRowView(title: Strings.Stats.Pane.compactTitle, detail: Strings.Stats.Pane.compactDetail, trailing: compactSwitch)
        dependentRows += [styleRow, intervalRow, temperatureRow, labelsRow, compactRow]
        return PreferencesSectionView(
            header: Strings.Stats.Pane.styleSection,
            rows: [styleRow, intervalRow, temperatureRow, labelsRow, compactRow]
        )
    }

    private func makeThresholdsSection() -> NSView {
        let rows = SystemMetric.defaultOrder.filter(\.hasThresholds).map(makeThresholdRow)
        return PreferencesSectionView(
            header: Strings.Stats.Pane.thresholdsSection,
            rows: rows,
            footer: Strings.Stats.Pane.thresholdsFooter
        )
    }

    private func makeThresholdRow(for metric: SystemMetric) -> NSView {
        let range = MetricThresholds.range(for: metric)
        let unit = metric == .temperature ? Strings.Stats.Pane.celsiusUnit : Strings.Stats.Pane.percentUnit
        let attention = makeThresholdField(metric, .attention, label: Strings.Stats.Pane.attentionLabel(metric: metric.displayName))
        let critical = makeThresholdField(metric, .critical, label: Strings.Stats.Pane.criticalLabel(metric: metric.displayName))
        let controls = PreferencesStyle.controlStack([
            Self.caption(Strings.Stats.Pane.attentionCaption),
            attention,
            Self.caption(Strings.Stats.Pane.criticalCaption),
            critical,
            Self.caption(unit)
        ])
        let row = PreferencesRowView(
            title: metric.displayName,
            detail: Strings.Stats.Pane.thresholdDetail(lower: Int(range.lowerBound), upper: Int(range.upperBound)),
            trailing: controls
        )
        thresholdRows[metric] = row
        dependentRows.append(row)
        return row
    }

    private func makeThresholdField(_ metric: SystemMetric, _ bound: ThresholdBound, label: String) -> NSTextField {
        let field = PreferencesStyle.numberField(
            width: PreferencesStyle.Metrics.numberFieldWidth - 16,
            accessibilityLabel: label,
            target: self,
            action: #selector(thresholdEdited(_:))
        )
        field.identifier = NSUserInterfaceItemIdentifier(Self.fieldKey(metric, bound))
        field.cell?.sendsActionOnEndEditing = true
        thresholdFields[Self.fieldKey(metric, bound)] = field
        return field
    }

    private static func caption(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = PreferencesStyle.Typography.caption
        label.textColor = PreferencesStyle.Colors.secondaryText
        return label
    }

    private nonisolated static func fieldKey(_ metric: SystemMetric, _ bound: ThresholdBound) -> String {
        "\(bound.rawValue).\(metric.rawValue)"
    }

    static func parse(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite else {
            return nil
        }
        return value
    }

    func applyThresholds(for metric: SystemMetric, attention: Double?, critical: Double?) {
        commit { preferences in
            let current = preferences.stats.thresholdPolicy.thresholds(for: metric)
            guard let fallback = current ?? MetricThresholds.defaults(for: metric) else {
                return
            }
            preferences.stats.setThresholds(
                MetricThresholds(attention: attention ?? fallback.attention, critical: critical ?? fallback.critical),
                for: metric
            )
        }
    }

    @objc private func masterToggled(_ sender: NSSwitch) {
        commit { $0.stats.isEnabled = sender.state == .on }
    }

    @objc private func labelsToggled(_ sender: NSSwitch) {
        commit { $0.stats.showsLabels = sender.state == .on }
    }

    @objc private func compactToggled(_ sender: NSSwitch) {
        commit { $0.stats.compactAutomatically = sender.state == .on }
    }

    @objc private func styleChanged(_ sender: NSPopUpButton) {
        guard StatsStyle.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let style = StatsStyle.allCases[sender.indexOfSelectedItem]
        commit { $0.stats.style = style }
    }

    @objc private func intervalChanged(_ sender: NSPopUpButton) {
        guard StatsRefreshInterval.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let interval = StatsRefreshInterval.allCases[sender.indexOfSelectedItem]
        commit { $0.stats.refreshSeconds = interval }
    }

    @objc private func temperatureUnitChanged(_ sender: NSPopUpButton) {
        guard TemperatureUnit.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let unit = TemperatureUnit.allCases[sender.indexOfSelectedItem]
        commit { $0.stats.temperatureUnit = unit }
    }

    @objc private func metricToggled(_ sender: NSButton) {
        let isOn = sender.state == .on
        let position = sender.tag
        commit { preferences in
            guard preferences.stats.metrics.indices.contains(position) else {
                return
            }
            preferences.stats.metrics[position].isOn = isOn
        }
    }

    @objc private func moveUpTapped(_ sender: NSButton) {
        moveMetric(at: sender.tag, by: -1)
    }

    @objc private func moveDownTapped(_ sender: NSButton) {
        moveMetric(at: sender.tag, by: 1)
    }

    @objc private func thresholdEdited(_ sender: NSTextField) {
        guard let key = sender.identifier?.rawValue else {
            return
        }
        let parts = key.split(separator: ".").map(String.init)
        guard parts.count == 2, let bound = ThresholdBound(rawValue: parts[0]), let metric = SystemMetric(rawValue: parts[1]) else {
            return
        }
        guard let value = Self.parse(sender.stringValue) else {
            reloadContent()
            return
        }
        applyThresholds(
            for: metric,
            attention: bound == .attention ? value : nil,
            critical: bound == .critical ? value : nil
        )
    }
}
