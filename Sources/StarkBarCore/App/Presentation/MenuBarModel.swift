import Foundation

struct MenuBarModel: Equatable, Sendable {
    struct Agent: Equatable, Sendable, Identifiable {
        var mascot: MascotKind
        var name: String
        var state: AssistantState
        var subagentCount: Int
        var isEnabled: Bool
        var isMuted: Bool
        var isPaused: Bool
        var tapAction: TapAction

        var id: MascotKind {
            mascot
        }

        var isActive: Bool {
            isEnabled && state.isVisibleOnTouchBar
        }

        var title: String {
            var flags: [String] = []
            if !isEnabled {
                flags.append(Strings.Presentation.MenuBar.disabledSuffix)
            }
            if isPaused {
                flags.append(Strings.Presentation.MenuBar.pausedSuffix)
            }
            if isMuted {
                flags.append(Strings.Presentation.MenuBar.mutedSuffix)
            }
            let stateText = isEnabled ? Strings.AgentStates.title(state) : Strings.AgentStates.title(.inactive)
            return Strings.Presentation.MenuBar.agentTitle(name: name, state: stateText, flags: flags)
        }

        var primaryActionTitle: String? {
            tapAction == .none ? nil : Strings.TapActions.name(tapAction)
        }

        var muteActionTitle: String {
            isMuted ? Strings.Presentation.MenuBar.unmute : Strings.Presentation.MenuBar.mute
        }

        var pauseActionTitle: String {
            isPaused ? Strings.Presentation.MenuBar.resume : Strings.Presentation.MenuBar.pause
        }
    }

    var agents: [Agent]

    init(agents: [Agent]) {
        self.agents = agents
    }

    init(lanes: [AgentLane], preferences: StarkBarPreferences) {
        let names = AgentNames(preferences: preferences)
        let order = preferences.orderedMascots
        agents = order.map { mascot in
            let lane = lanes.first { $0.mascot == mascot } ?? AgentLane(mascot: mascot, state: .inactive)
            let agent = preferences[agent: mascot]
            return Agent(
                mascot: mascot,
                name: names.name(for: mascot),
                state: lane.state,
                subagentCount: lane.subagentCount,
                isEnabled: preferences.isEnabled(mascot),
                isMuted: agent.isMuted,
                isPaused: agent.isPaused,
                tapAction: agent.tapAction
            )
        }
    }

    var activeCount: Int {
        agents.filter(\.isActive).count
    }

    var badgeText: String? {
        activeCount > 0 ? String(activeCount) : nil
    }

    var summary: String {
        let active = agents.filter(\.isActive)
        guard !active.isEmpty else {
            return Strings.Presentation.MenuBar.noAgentsActive
        }
        return Strings.Menu.statusLine(active.map { (name: $0.name, state: $0.state) })
    }

    var toolTip: String {
        activeCount == 0 ? Strings.Presentation.MenuBar.toolTip : Strings.Menu.toolTip(status: summary)
    }

    var accessibilityLabel: String {
        activeCount == 0 ? summary : "\(Strings.Presentation.MenuBar.badgeAccessibility(activeCount: activeCount)): \(summary)"
    }
}
