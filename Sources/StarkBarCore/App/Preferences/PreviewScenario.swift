import Foundation

enum PreviewScenario: String, CaseIterable {
    case thinking
    case working
    case waiting
    case completed
    case error

    var state: AssistantState {
        switch self {
        case .thinking:
            return .thinking
        case .working:
            return .working
        case .waiting:
            return .waiting
        case .completed:
            return .completed
        case .error:
            return .error
        }
    }

    var title: String {
        switch self {
        case .thinking:
            return Strings.Preview.thinking
        case .working:
            return Strings.Preview.working
        case .waiting:
            return Strings.Preview.waiting
        case .completed:
            return Strings.Preview.completed
        case .error:
            return Strings.Preview.error
        }
    }
}

@MainActor
final class PreviewScenarioStore {
    private let observers = NSHashTable<HologramPreviewStrip>.weakObjects()

    var scenario: PreviewScenario = .working {
        didSet {
            guard scenario != oldValue else {
                return
            }
            observers.allObjects.forEach { $0.scenarioDidChange() }
        }
    }

    func observe(_ strip: HologramPreviewStrip) {
        observers.add(strip)
    }
}
