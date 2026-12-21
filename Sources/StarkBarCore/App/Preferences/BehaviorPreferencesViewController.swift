import AppKit

@MainActor
final class BehaviorPreferencesViewController: PreferencesPaneViewController {
    private lazy var motionSwitch = PreferencesStyle.switchControl(
        accessibilityLabel: Strings.Behavior.reducedMotion,
        target: self,
        action: #selector(motionToggled(_:))
    )
    private lazy var recoverySwitch = PreferencesStyle.switchControl(
        accessibilityLabel: Strings.Behavior.recoveryEnabled,
        target: self,
        action: #selector(recoveryToggled(_:))
    )
    private lazy var idleSwitch = PreferencesStyle.switchControl(
        accessibilityLabel: Strings.Behavior.showsIdle,
        target: self,
        action: #selector(idleToggled(_:))
    )
    private let livePreview = BarLivePreviewView()
    private var recoveryIntervalRow: PreferencesRowView?
    private var limitRow: PreferencesRowView?
    private var hudRows: [PreferencesRowView] = []
    private var pinnedSwitches: [MascotKind: NSSwitch] = [:]
    private lazy var modePopUp = makePopUp(
        titles: [Strings.BarPriority.modeAll, Strings.BarPriority.modeLimit],
        label: Strings.BarPriority.modeTitle,
        action: #selector(barModeChanged(_:))
    )
    private lazy var limitPopUp = makePopUp(
        titles: BarPreferences.Limits.limit.map(Strings.BarPriority.limitValue),
        label: Strings.BarPriority.limitTitle,
        action: #selector(limitChanged(_:))
    )
    private lazy var criterionPopUp = makePopUp(
        titles: BarCriterion.allCases.map(Self.criterionName),
        label: Strings.BarPriority.criterionTitle,
        action: #selector(criterionChanged(_:))
    )
    private lazy var idlePopUp = makePopUp(
        titles: IdleStyle.allCases.map(Self.idleName),
        label: Strings.BarPriority.idleTitle,
        action: #selector(idleStyleChanged(_:))
    )
    private lazy var effectsControl: SliderControl = {
        let control = SliderControl(range: 0...1, accessibilityLabel: Strings.Effects.intensityTitle) { Strings.percent($0) }
        control.onChange = { [weak self] value in
            self?.commit { $0.bar.effectsIntensityPercent = Int((value * 100).rounded()) }
        }
        return control
    }()
    private lazy var surfacePopUp = makePopUp(
        titles: PresentationSurface.allCases.map(Strings.Presentation.surfaceName(_:)),
        label: Strings.Presentation.surfaceTitle,
        action: #selector(surfaceChanged(_:))
    )
    private lazy var hudPositionPopUp = makePopUp(
        titles: HUDPosition.allCases.map(Strings.Presentation.positionName(_:)),
        label: Strings.Presentation.hudPositionTitle,
        action: #selector(hudPositionChanged(_:))
    )
    private lazy var hudSizePopUp = makePopUp(
        titles: HUDSize.allCases.map(Strings.Presentation.sizeName(_:)),
        label: Strings.Presentation.hudSizeTitle,
        action: #selector(hudSizeChanged(_:))
    )

    private nonisolated static func criterionName(_ criterion: BarCriterion) -> String {
        switch criterion {
        case .urgencia:
            return Strings.BarPriority.criterionUrgency
        case .ordemFixa:
            return Strings.BarPriority.criterionFixedOrder
        case .recente:
            return Strings.BarPriority.criterionRecent
        }
    }

    private nonisolated static func idleName(_ style: IdleStyle) -> String {
        switch style {
        case .esmaecidos:
            return Strings.BarPriority.idleDimmed
        case .ocultos:
            return Strings.BarPriority.idleHidden
        }
    }

    private func makePopUp(titles: [String], label: String, action: Selector) -> NSPopUpButton {
        PreferencesStyle.popUp(titles: titles, accessibilityLabel: label, target: self, action: action)
    }

    func popUpForTesting(_ name: String) -> NSPopUpButton? {
        switch name {
        case "mode":
            return modePopUp
        case "limit":
            return limitPopUp
        case "criterion":
            return criterionPopUp
        case "idle":
            return idlePopUp
        case "surface":
            return surfacePopUp
        case "hudPosition":
            return hudPositionPopUp
        case "hudSize":
            return hudSizePopUp
        default:
            return nil
        }
    }

    var effectsControlForTesting: SliderControl {
        effectsControl
    }

    func pinnedSwitchForTesting(_ mascot: MascotKind) -> NSSwitch? {
        pinnedSwitches[mascot]
    }

    convenience init(host: PreferencesHost, previewScenarios: PreviewScenarioStore) {
        self.init(pane: .behavior, host: host, previewScenarios: previewScenarios)
    }

    override func makeSections() -> [NSView] {
        let intervalRow = makeDurationRow(.recoveryInterval)
        recoveryIntervalRow = intervalRow
        return [PreferencesSectionView(
            header: Strings.Effects.previewSection,
            rows: [livePreview],
            footer: Strings.Effects.previewCaption
        )] + makeBarSections() + [
            PreferencesSectionView(
                header: Strings.Behavior.feedbackSection,
                rows: [.completedFeedback, .errorFeedback].map(makeDurationRow)
            ),
            PreferencesSectionView(
                header: Strings.Behavior.waitSection,
                rows: [.attentionAfter, .urgentAfter].map(makeDurationRow),
                footer: Strings.Behavior.waitFooter
            ),
            PreferencesSectionView(
                header: Strings.Behavior.motionSection,
                rows: [PreferencesRowView(
                    title: Strings.Behavior.reducedMotion,
                    detail: Strings.Behavior.reducedMotionDetail,
                    trailing: motionSwitch
                )]
            ),
            PreferencesSectionView(
                header: Strings.Behavior.touchBarSection,
                rows: [
                    PreferencesRowView(
                        title: Strings.Behavior.recoveryEnabled,
                        detail: Strings.Behavior.recoveryEnabledDetail,
                        trailing: recoverySwitch
                    ),
                    intervalRow,
                    PreferencesRowView(title: Strings.Behavior.showsIdle, detail: Strings.Behavior.showsIdleDetail, trailing: idleSwitch)
                ],
                footer: Strings.Behavior.touchBarFooter
            )
        ]
    }

    override func reload() {
        guard let preferences = host?.currentPreferences else {
            return
        }
        reloadDurationControls(from: preferences)
        motionSwitch.state = preferences.forcesReducedMotion ? .on : .off
        recoverySwitch.state = preferences.touchBar.recoveryEnabled ? .on : .off
        idleSwitch.state = preferences.touchBar.showsIdleAgents ? .on : .off
        recoveryIntervalRow?.setEnabled(preferences.touchBar.recoveryEnabled)
        reloadBarControls(from: preferences)
        livePreview.apply(preferences)
    }

    private func makeBarSections() -> [NSView] {
        let limitRow = PreferencesRowView(title: Strings.BarPriority.limitTitle, detail: Strings.BarPriority.limitDetail, trailing: limitPopUp)
        self.limitRow = limitRow
        var barRows = [
            PreferencesRowView(title: Strings.BarPriority.modeTitle, detail: Strings.BarPriority.modeDetail, trailing: modePopUp),
            limitRow,
            PreferencesRowView(title: Strings.BarPriority.criterionTitle, detail: Strings.BarPriority.criterionDetail, trailing: criterionPopUp),
            PreferencesRowView(title: Strings.BarPriority.idleTitle, detail: Strings.BarPriority.idleDetail, trailing: idlePopUp)
        ]
        for mascot in MascotKind.allCases {
            let toggle = PreferencesStyle.switchControl(
                accessibilityLabel: Strings.BarPriority.pinnedLabel(agent: mascot.displayName),
                target: self,
                action: #selector(pinnedToggled(_:))
            )
            toggle.identifier = NSUserInterfaceItemIdentifier(mascot.rawValue)
            pinnedSwitches[mascot] = toggle
            barRows.append(PreferencesRowView(title: "\(Strings.BarPriority.pinnedTitle): \(mascot.displayName)", detail: Strings.BarPriority.pinnedDetail, trailing: toggle))
        }
        let hudPositionRow = PreferencesRowView(title: Strings.Presentation.hudPositionTitle, trailing: hudPositionPopUp)
        let hudSizeRow = PreferencesRowView(title: Strings.Presentation.hudSizeTitle, trailing: hudSizePopUp)
        hudRows = [hudPositionRow, hudSizeRow]
        return [
            PreferencesSectionView(header: Strings.BarPriority.section, rows: barRows, footer: Strings.BarPriority.footer),
            PreferencesSectionView(
                header: Strings.Effects.section,
                rows: [PreferencesRowView(title: Strings.Effects.intensityTitle, detail: Strings.Effects.intensityDetail, trailing: effectsControl)]
            ),
            PreferencesSectionView(
                header: Strings.Presentation.section,
                rows: [
                    PreferencesRowView(title: Strings.Presentation.surfaceTitle, detail: Strings.Presentation.surfaceDetail, trailing: surfacePopUp),
                    hudPositionRow,
                    hudSizeRow
                ],
                footer: Strings.Presentation.hudFooter
            )
        ]
    }

    private func reloadBarControls(from preferences: StarkBarPreferences) {
        let bar = preferences.bar
        modePopUp.selectItem(at: BarMode.allCases.firstIndex(of: bar.mode) ?? 0)
        limitPopUp.selectItem(at: bar.limit - BarPreferences.Limits.limit.lowerBound)
        criterionPopUp.selectItem(at: BarCriterion.allCases.firstIndex(of: bar.criterion) ?? 0)
        idlePopUp.selectItem(at: IdleStyle.allCases.firstIndex(of: bar.idleStyle) ?? 0)
        effectsControl.update(value: bar.effectsIntensity)
        limitRow?.setEnabled(bar.mode == .limitar)
        for (mascot, toggle) in pinnedSwitches {
            toggle.state = bar.pinned.contains(mascot) ? .on : .off
        }
        let presentation = preferences.presentation
        surfacePopUp.selectItem(at: PresentationSurface.allCases.firstIndex(of: presentation.surface) ?? 0)
        hudPositionPopUp.selectItem(at: HUDPosition.allCases.firstIndex(of: presentation.hudPosition) ?? 0)
        hudSizePopUp.selectItem(at: HUDSize.allCases.firstIndex(of: presentation.hudSize) ?? 0)
        let usesHUD = presentation.surface == .hudFlutuante || presentation.surface == .automatico
        hudRows.forEach { $0.setEnabled(usesHUD) }
    }

    @objc private func barModeChanged(_ sender: NSPopUpButton) {
        guard BarMode.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let mode = BarMode.allCases[sender.indexOfSelectedItem]
        commit { $0.bar.mode = mode }
    }

    @objc private func limitChanged(_ sender: NSPopUpButton) {
        let limit = BarPreferences.Limits.limit.lowerBound + sender.indexOfSelectedItem
        commit { $0.bar.limit = limit }
    }

    @objc private func criterionChanged(_ sender: NSPopUpButton) {
        guard BarCriterion.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let criterion = BarCriterion.allCases[sender.indexOfSelectedItem]
        commit { $0.bar.criterion = criterion }
    }

    @objc private func idleStyleChanged(_ sender: NSPopUpButton) {
        guard IdleStyle.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let style = IdleStyle.allCases[sender.indexOfSelectedItem]
        commit { $0.bar.idleStyle = style }
    }

    @objc private func pinnedToggled(_ sender: NSSwitch) {
        guard let mascot = sender.identifier.flatMap({ MascotKind(rawValue: $0.rawValue) }) else {
            return
        }
        let pinned = sender.state == .on
        commit {
            if pinned {
                $0.bar.pinned.insert(mascot)
            } else {
                $0.bar.pinned.remove(mascot)
            }
        }
    }

    @objc private func surfaceChanged(_ sender: NSPopUpButton) {
        guard PresentationSurface.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let surface = PresentationSurface.allCases[sender.indexOfSelectedItem]
        commit { $0.presentation.surface = surface }
    }

    @objc private func hudPositionChanged(_ sender: NSPopUpButton) {
        guard HUDPosition.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let position = HUDPosition.allCases[sender.indexOfSelectedItem]
        commit { $0.presentation.hudPosition = position }
    }

    @objc private func hudSizeChanged(_ sender: NSPopUpButton) {
        guard HUDSize.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let size = HUDSize.allCases[sender.indexOfSelectedItem]
        commit { $0.presentation.hudSize = size }
    }

    @objc private func motionToggled(_ sender: NSSwitch) {
        commit { $0.forcesReducedMotion = sender.state == .on }
    }

    @objc private func recoveryToggled(_ sender: NSSwitch) {
        commit { $0.touchBar.recoveryEnabled = sender.state == .on }
    }

    @objc private func idleToggled(_ sender: NSSwitch) {
        commit { $0.touchBar.showsIdleAgents = sender.state == .on }
    }
}
