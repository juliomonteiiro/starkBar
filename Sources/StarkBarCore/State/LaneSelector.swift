import Foundation

struct BarSelectionPolicy: Equatable, Sendable {
    static let standard = BarSelectionPolicy()

    var mode: BarMode
    var limit: Int
    var criterion: BarCriterion
    var pinned: Set<MascotKind>
    var idleStyle: IdleStyle
    var order: [MascotKind]

    init(
        mode: BarMode = BarPreferences.Defaults.mode,
        limit: Int = BarPreferences.Defaults.limit,
        criterion: BarCriterion = BarPreferences.Defaults.criterion,
        pinned: Set<MascotKind> = BarPreferences.Defaults.pinned,
        idleStyle: IdleStyle = BarPreferences.Defaults.idleStyle,
        order: [MascotKind] = MascotKind.allCases
    ) {
        self.mode = mode
        self.limit = limit
        self.criterion = criterion
        self.pinned = pinned
        self.idleStyle = idleStyle
        self.order = order
    }

    init(bar: BarPreferences, order: [MascotKind]) {
        let clean = bar.sanitized()
        self.init(
            mode: clean.mode,
            limit: clean.limit,
            criterion: clean.criterion,
            pinned: clean.pinned,
            idleStyle: clean.idleStyle,
            order: order
        )
    }

    init(preferences: StarkBarPreferences) {
        self.init(bar: preferences.bar, order: preferences.orderedMascots)
    }
}

enum LaneShownReason: Equatable, Sendable {
    case pinned
    case active
    case priority(rank: Int)
    case idleDimmed
}

enum LaneHiddenReason: Equatable, Sendable {
    case disabled
    case idleHidden
    case overLimit(limit: Int)
}

struct LaneSelection: Equatable, Sendable {
    struct Shown: Equatable, Sendable {
        var mascot: MascotKind
        var reason: LaneShownReason
        var isDimmed: Bool
    }

    struct Hidden: Equatable, Sendable {
        var mascot: MascotKind
        var reason: LaneHiddenReason
    }

    var shown: [Shown]
    var hidden: [Hidden]
    var policy: BarSelectionPolicy

    static let empty = LaneSelection(shown: [], hidden: [], policy: .standard)

    var mascots: [MascotKind] {
        shown.map(\.mascot)
    }

    func isDimmed(_ mascot: MascotKind) -> Bool {
        shown.first { $0.mascot == mascot }?.isDimmed ?? false
    }

    func isShown(_ mascot: MascotKind) -> Bool {
        shown.contains { $0.mascot == mascot }
    }

    func hiddenReason(of mascot: MascotKind) -> LaneHiddenReason? {
        hidden.first { $0.mascot == mascot }?.reason
    }
}

enum LaneSelector {
    static let maximumVisible = BarPreferences.Defaults.limit

    static func rank(of state: AssistantState) -> Int {
        switch state {
        case .waiting:
            return 0
        case .error:
            return 1
        case .working:
            return 2
        case .thinking:
            return 3
        case .completed, .idle, .inactive:
            return 4
        }
    }

    static func select(from lanes: [AgentLane], order: [MascotKind], limit: Int = maximumVisible) -> [MascotKind] {
        let policy = BarSelectionPolicy(
            mode: .limitar, limit: limit, criterion: .urgencia, pinned: [], idleStyle: .ocultos, order: order
        )
        return select(lanes: lanes, policy: policy).mascots
    }

    static func select(lanes: [AgentLane], policy: BarSelectionPolicy) -> LaneSelection {
        let position = Dictionary(
            policy.order.enumerated().map { ($1, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let byMascot = Dictionary(lanes.map { ($0.mascot, $0) }, uniquingKeysWith: { _, last in last })
        let ordered = policy.order.compactMap { byMascot[$0] }

        var hidden: [LaneSelection.Hidden] = []
        var eligible: [AgentLane] = []
        for lane in ordered {
            guard lane.isEnabled else {
                hidden.append(.init(mascot: lane.mascot, reason: .disabled))
                continue
            }
            let isPinned = policy.pinned.contains(lane.mascot)
            let showsIdle = policy.idleStyle == .esmaecidos || lane.presentsWhenIdle
            guard lane.isActive || isPinned || showsIdle else {
                hidden.append(.init(mascot: lane.mascot, reason: .idleHidden))
                continue
            }
            eligible.append(lane)
        }

        var shown: [LaneSelection.Shown] = []
        switch policy.mode {
        case .todos:
            shown = eligible.map { lane in
                let reason: LaneShownReason = policy.pinned.contains(lane.mascot)
                    ? .pinned
                    : (lane.isActive ? .active : .idleDimmed)
                return .init(mascot: lane.mascot, reason: reason, isDimmed: !lane.isActive)
            }
        case .limitar:
            let limit = max(0, policy.limit)
            let pinnedLanes = eligible.filter { policy.pinned.contains($0.mascot) }
            let pool = eligible.filter { !policy.pinned.contains($0.mascot) }
            let ranked = pool.sorted { precedes($0, $1, criterion: policy.criterion, position: position) }
            let slots = max(0, limit - pinnedLanes.count)
            shown = pinnedLanes.map { .init(mascot: $0.mascot, reason: .pinned, isDimmed: !$0.isActive) }
            for (index, lane) in ranked.enumerated() {
                if index < slots {
                    let reason: LaneShownReason = lane.isActive ? .priority(rank: index + 1) : .idleDimmed
                    shown.append(.init(mascot: lane.mascot, reason: reason, isDimmed: !lane.isActive))
                } else {
                    hidden.append(.init(mascot: lane.mascot, reason: .overLimit(limit: limit)))
                }
            }
        }

        let sortKey: (MascotKind) -> Int = { position[$0] ?? .max }
        shown.sort { sortKey($0.mascot) < sortKey($1.mascot) }
        hidden.sort { sortKey($0.mascot) < sortKey($1.mascot) }
        return LaneSelection(shown: shown, hidden: hidden, policy: policy)
    }

    private static func precedes(
        _ lhs: AgentLane,
        _ rhs: AgentLane,
        criterion: BarCriterion,
        position: [MascotKind: Int]
    ) -> Bool {
        if lhs.isActive != rhs.isActive {
            return lhs.isActive
        }
        let leftPosition = position[lhs.mascot] ?? .max
        let rightPosition = position[rhs.mascot] ?? .max
        let leftRecent = lhs.lastActivityAt ?? .distantPast
        let rightRecent = rhs.lastActivityAt ?? .distantPast
        switch (lhs.isActive, criterion) {
        case (true, .urgencia):
            let left = rank(of: lhs.state)
            let right = rank(of: rhs.state)
            if left != right {
                return left < right
            }
            if leftRecent != rightRecent {
                return leftRecent > rightRecent
            }
            return leftPosition < rightPosition
        case (true, .ordemFixa), (false, .ordemFixa):
            return leftPosition < rightPosition
        default:
            if leftRecent != rightRecent {
                return leftRecent > rightRecent
            }
            return leftPosition < rightPosition
        }
    }
}
