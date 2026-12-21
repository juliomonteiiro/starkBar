import AppKit

enum BarPreviewScenario: Int, CaseIterable, Sendable {
    case allActive
    case waitingMix
    case singleError
    case allIdle

    var title: String {
        switch self {
        case .allActive:
            return Strings.Effects.previewAllActive
        case .waitingMix:
            return Strings.Effects.previewWaiting
        case .singleError:
            return Strings.Effects.previewError
        case .allIdle:
            return Strings.Effects.previewIdle
        }
    }

    var next: BarPreviewScenario {
        let all = Self.allCases
        return all[(all.firstIndex(of: self).map { $0 + 1 } ?? 0) % all.count]
    }

    func lanes(order: [MascotKind], now: Date) -> [AgentLane] {
        let script = states
        return MascotKind.allCases.map { mascot in
            let position = order.firstIndex(of: mascot) ?? MascotKind.allCases.firstIndex(of: mascot) ?? 0
            let entry = script[position % script.count]
            let recency = now.addingTimeInterval(-Double(position) * 4)
            return AgentLane(
                mascot: mascot,
                state: entry.state,
                subagentCount: entry.subagents,
                sessionCount: entry.state.isVisibleOnTouchBar ? entry.sessions : 0,
                urgency: entry.state == .waiting ? .urgent : .calm,
                lastActivityAt: entry.state.isVisibleOnTouchBar ? recency : nil
            )
        }
    }

    private typealias Entry = (state: AssistantState, sessions: Int, subagents: Int)

    private var states: [Entry] {
        switch self {
        case .allActive:
            return [(.working, 2, 2), (.thinking, 1, 0), (.working, 1, 3), (.thinking, 2, 0), (.working, 1, 1)]
        case .waitingMix:
            return [(.working, 2, 1), (.thinking, 1, 0), (.waiting, 1, 0), (.idle, 0, 0), (.inactive, 0, 0)]
        case .singleError:
            return [(.idle, 0, 0), (.error, 1, 0), (.idle, 0, 0), (.inactive, 0, 0), (.idle, 0, 0)]
        case .allIdle:
            return [(.idle, 0, 0), (.inactive, 0, 0), (.idle, 0, 0), (.inactive, 0, 0), (.idle, 0, 0)]
        }
    }
}

@MainActor
final class BarLivePreviewView: NSView {
    static let stepInterval: TimeInterval = 3.2
    static let height: CGFloat = 64

    let status: TouchBarStatusView
    private let backdrop = NSView()
    private let caption = NSTextField(labelWithString: "")
    private let time: () -> Date
    private var preferences = StarkBarPreferences.standard
    private var timer: Timer?
    private(set) var scenario: BarPreviewScenario = .allActive

    init(environment: HologramEnvironment = .system, time: @escaping () -> Date = { Date() }) {
        self.time = time
        status = TouchBarStatusView(environment: environment)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        backdrop.wantsLayer = true
        backdrop.layer?.backgroundColor = NSColor.black.cgColor
        backdrop.layer?.cornerRadius = 10
        status.translatesAutoresizingMaskIntoConstraints = false
        caption.font = PreferencesStyle.Typography.caption
        caption.textColor = PreferencesStyle.Colors.secondaryText
        caption.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backdrop)
        backdrop.addSubview(status)
        addSubview(caption)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height + 22),
            backdrop.topAnchor.constraint(equalTo: topAnchor, constant: PreferencesStyle.Spacing.m),
            backdrop.centerXAnchor.constraint(equalTo: centerXAnchor),
            backdrop.heightAnchor.constraint(equalToConstant: Self.height - PreferencesStyle.Spacing.m),
            backdrop.widthAnchor.constraint(equalToConstant: BarSlotLayout.make(forCount: MascotKind.allCases.count).width + 40),
            status.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            status.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            caption.centerXAnchor.constraint(equalTo: centerXAnchor),
            caption.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -PreferencesStyle.Spacing.xs)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(Strings.Effects.previewAccessibilityLabel)
        refreshLanes()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var isLooping: Bool {
        timer != nil
    }

    func apply(_ newPreferences: StarkBarPreferences) {
        preferences = newPreferences
        status.apply(appearance: TouchBarAppearance(preferences: newPreferences), reducesMotion: reducesMotion)
        refreshLanes()
    }

    func show(_ newScenario: BarPreviewScenario) {
        scenario = newScenario
        refreshLanes()
    }

    func advance() {
        show(scenario.next)
    }

    func startLoop() {
        guard timer == nil else {
            return
        }
        timer = CommonModeTimer.schedule(interval: Self.stepInterval) { [weak self] in
            self?.advance()
        }
    }

    func stopLoop() {
        timer?.invalidate()
        timer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopLoop()
        } else {
            startLoop()
        }
    }

    private var reducesMotion: Bool {
        preferences.forcesReducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func refreshLanes() {
        caption.stringValue = scenario.title
        let lanes = preferences.presentedLanes(from: scenario.lanes(order: preferences.orderedMascots, now: time()))
        status.apply(lanes: lanes, reducesMotion: reducesMotion)
    }
}
