import Foundation

enum IntegrationMode: String, CaseIterable, Codable, Hashable, Sendable {
    case cliHooks
    case alternativeCommand
    case ideExtension
    case manual

    static let standard = IntegrationMode.cliHooks
}
