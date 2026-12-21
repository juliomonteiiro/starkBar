import Foundation

struct AgentDefinition: Sendable {
    let source: AgentSource
    let mascot: MascotKind
    let productName: String
    let route: String
    let testedVersion: String?
    let palette: AgentPalette
    let symbolName: String
    let adapter: any AgentAdapter

    var id: String {
        source.rawValue
    }

    var name: String {
        mascot.displayName
    }

    var isImplemented: Bool {
        adapter.isImplemented
    }
}
