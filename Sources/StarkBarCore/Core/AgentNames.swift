import Foundation

struct AgentNames: Equatable, Sendable {
    static let standard = AgentNames(names: [:])

    private let names: [MascotKind: String]

    init(names: [MascotKind: String]) {
        self.names = names
    }

    init(preferences: StarkBarPreferences) {
        self.init(names: Dictionary(uniqueKeysWithValues: MascotKind.allCases.map { ($0, preferences.displayName(for: $0)) }))
    }

    func name(for mascot: MascotKind) -> String {
        guard let name = names[mascot], !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return mascot.displayName
        }
        return name
    }

    func joined(separator: String, order: [MascotKind] = MascotKind.allCases) -> String {
        order.map(name(for:)).joined(separator: separator)
    }
}
