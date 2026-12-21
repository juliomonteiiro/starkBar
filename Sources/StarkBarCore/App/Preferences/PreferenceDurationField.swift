import Foundation

@MainActor
struct PreferenceDurationField {
    enum Unit {
        case seconds
        case minutes

        var secondsPerUnit: TimeInterval {
            switch self {
            case .seconds:
                return 1
            case .minutes:
                return 60
            }
        }

        var label: String {
            switch self {
            case .seconds:
                return Strings.secondsUnit
            case .minutes:
                return Strings.minutesUnit
            }
        }
    }

    let id: String
    let title: String
    let detail: String?
    let keyPath: WritableKeyPath<StarkBarPreferences, TimeInterval>
    let unit: Unit
    let increment: Double
    private let secondsRange: (StarkBarPreferences) -> ClosedRange<TimeInterval>

    private init(
        id: String,
        title: String,
        detail: String?,
        keyPath: WritableKeyPath<StarkBarPreferences, TimeInterval>,
        unit: Unit,
        increment: Double,
        secondsRange: @escaping (StarkBarPreferences) -> ClosedRange<TimeInterval>
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.keyPath = keyPath
        self.unit = unit
        self.increment = increment
        self.secondsRange = secondsRange
    }

    static let completedFeedback = PreferenceDurationField(
        id: "completedFeedback",
        title: Strings.Behavior.completedFeedback,
        detail: Strings.Behavior.completedFeedbackDetail,
        keyPath: \.completedFeedbackSeconds,
        unit: .seconds,
        increment: 0.1,
        secondsRange: { _ in StarkBarPreferences.Limits.feedbackSeconds }
    )

    static let errorFeedback = PreferenceDurationField(
        id: "errorFeedback",
        title: Strings.Behavior.errorFeedback,
        detail: Strings.Behavior.errorFeedbackDetail,
        keyPath: \.errorFeedbackSeconds,
        unit: .seconds,
        increment: 0.1,
        secondsRange: { _ in StarkBarPreferences.Limits.feedbackSeconds }
    )

    static let attentionAfter = PreferenceDurationField(
        id: "attentionAfter",
        title: Strings.Behavior.attentionAfter,
        detail: Strings.Behavior.attentionAfterDetail,
        keyPath: \.attentionAfterSeconds,
        unit: .seconds,
        increment: 1,
        secondsRange: { _ in StarkBarPreferences.Limits.attentionAfterSeconds }
    )

    static let urgentAfter = PreferenceDurationField(
        id: "urgentAfter",
        title: Strings.Behavior.urgentAfter,
        detail: Strings.Behavior.urgentAfterDetail,
        keyPath: \.urgentAfterSeconds,
        unit: .seconds,
        increment: 5,
        secondsRange: { StarkBarPreferences.urgentRange(forAttention: $0.attentionAfterSeconds) }
    )

    static let inactivityTimeout = PreferenceDurationField(
        id: "inactivityTimeout",
        title: Strings.Advanced.inactivityTimeout,
        detail: Strings.Advanced.inactivityTimeoutDetail,
        keyPath: \.inactivityTimeoutSeconds,
        unit: .minutes,
        increment: 5,
        secondsRange: { _ in StarkBarPreferences.Limits.inactivityTimeoutSeconds }
    )

    static let staleWorkTimeout = PreferenceDurationField(
        id: "staleWorkTimeout",
        title: Strings.Advanced.staleWorkTimeout,
        detail: Strings.Advanced.staleWorkTimeoutDetail,
        keyPath: \.staleWorkTimeoutSeconds,
        unit: .minutes,
        increment: 1,
        secondsRange: { _ in StarkBarPreferences.Limits.staleWorkTimeoutSeconds }
    )

    static let recoveryInterval = PreferenceDurationField(
        id: "recoveryInterval",
        title: Strings.Behavior.recoveryInterval,
        detail: Strings.Behavior.recoveryIntervalDetail,
        keyPath: \.touchBar.recoverySeconds,
        unit: .seconds,
        increment: 1,
        secondsRange: { _ in TouchBarPreferences.Limits.recoverySeconds }
    )

    static let all: [PreferenceDurationField] = [
        completedFeedback, errorFeedback, attentionAfter, urgentAfter, inactivityTimeout, staleWorkTimeout, recoveryInterval
    ]

    var unitLabel: String {
        unit.label
    }

    func range(in preferences: StarkBarPreferences) -> ClosedRange<Double> {
        let seconds = secondsRange(preferences)
        return (seconds.lowerBound / unit.secondsPerUnit)...(seconds.upperBound / unit.secondsPerUnit)
    }

    func displayValue(in preferences: StarkBarPreferences) -> Double {
        preferences[keyPath: keyPath] / unit.secondsPerUnit
    }

    func apply(_ displayValue: Double, to preferences: inout StarkBarPreferences) {
        preferences[keyPath: keyPath] = roundedToIncrement(displayValue) * unit.secondsPerUnit
        preferences = preferences.sanitized()
    }

    func roundedToIncrement(_ displayValue: Double) -> Double {
        let steps = (displayValue / increment).rounded()
        return (steps * increment * 1_000_000).rounded() / 1_000_000
    }

    func format(_ displayValue: Double, locale: Locale = .current) -> String {
        "\(Strings.number(displayValue, locale: locale)) \(unitLabel)"
    }
}
