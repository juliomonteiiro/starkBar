import Foundation

struct HookTargetStatus: Equatable {
    var target: AgentSource
    var isInstalled: Bool
    var isOutdated: Bool
    var configurationPath: String
    var forwarderPath: String?
    var installedForwarderVersion: String?
    var bundledForwarderVersion: String?
    var isAvailable = true
}
