import AppKit

enum StatsPreviewState: Equatable {
    case live
    case disabled
    case noMetrics
    case waiting
    case unavailable

    static func resolve(stats: StatsPreferences, snapshot: MetricsSnapshot) -> StatsPreviewState {
        guard stats.isEnabled else {
            return .disabled
        }
        let enabled = stats.enabledMetrics
        guard !enabled.isEmpty else {
            return .noMetrics
        }
        if !StatsReadout.displayed(stats: stats, snapshot: snapshot).isEmpty {
            return .live
        }
        let pending = enabled.contains { metric in
            let reason = snapshot.reading(for: metric).unavailableReason
            return reason == .notYetSampled || reason == .disabled
        }
        return pending ? .waiting : .unavailable
    }

    var message: String? {
        switch self {
        case .live:
            return nil
        case .disabled:
            return Strings.Stats.Pane.previewDisabled
        case .noMetrics:
            return Strings.Stats.Pane.previewNoMetrics
        case .waiting:
            return Strings.Stats.Pane.previewWaiting
        case .unavailable:
            return Strings.Stats.Pane.previewUnavailable
        }
    }
}

@MainActor
final class StatsLivePreviewView: NSView {
    static let height: CGFloat = 64
    static let stripMaximumWidth: CGFloat = 520
    static let stripInset: CGFloat = 24

    let strip: SystemStatsStripView
    private let backdrop = NSView()
    private let messageLabel = NSTextField(labelWithString: "")
    private var stats = StatsPreferences()
    private var snapshot = MetricsSnapshot.empty(at: Date(timeIntervalSince1970: 0))
    private(set) var state = StatsPreviewState.waiting

    init(environment: HologramEnvironment = .system) {
        strip = SystemStatsStripView(environment: environment)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        backdrop.wantsLayer = true
        backdrop.layer?.backgroundColor = NSColor.black.cgColor
        backdrop.layer?.cornerRadius = 10
        strip.translatesAutoresizingMaskIntoConstraints = false
        strip.maximumWidth = Self.stripMaximumWidth
        messageLabel.font = PreferencesStyle.Typography.caption
        messageLabel.textColor = NSColor(white: 1, alpha: 0.7)
        messageLabel.alignment = .center
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backdrop)
        backdrop.addSubview(strip)
        backdrop.addSubview(messageLabel)
        let preferredWidth = backdrop.widthAnchor.constraint(equalToConstant: Self.stripMaximumWidth + 40)
        preferredWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            preferredWidth,
            heightAnchor.constraint(equalToConstant: Self.height),
            backdrop.topAnchor.constraint(equalTo: topAnchor, constant: PreferencesStyle.Spacing.m),
            backdrop.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -PreferencesStyle.Spacing.m),
            backdrop.centerXAnchor.constraint(equalTo: centerXAnchor),
            backdrop.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: PreferencesStyle.Spacing.m),
            backdrop.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -PreferencesStyle.Spacing.m),
            strip.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            strip.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            messageLabel.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(Strings.Stats.Pane.previewAccessibilityLabel)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var message: String {
        messageLabel.stringValue
    }

    var isMessageVisible: Bool {
        !messageLabel.isHidden
    }

    override func layout() {
        super.layout()
        let available = max(backdrop.bounds.width - Self.stripInset, 0)
        if available > 0 {
            strip.maximumWidth = min(Self.stripMaximumWidth, available)
        }
    }

    func apply(preferences: StarkBarPreferences) {
        stats = preferences.stats
        strip.apply(effectsIntensity: preferences.bar.effectsIntensity)
        strip.apply(reducesMotion: preferences.forcesReducedMotion ? true : nil)
        strip.apply(stats: preferences.stats)
        refresh()
    }

    func apply(snapshot newSnapshot: MetricsSnapshot) {
        snapshot = newSnapshot
        strip.apply(snapshot: newSnapshot)
        refresh()
    }

    private func refresh() {
        state = StatsPreviewState.resolve(stats: stats, snapshot: snapshot)
        let text = state.message
        messageLabel.stringValue = text ?? ""
        messageLabel.isHidden = text == nil
        strip.isHidden = text != nil
    }
}
