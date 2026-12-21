import Foundation

enum TestPaths {
    static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static let forwarderURL = repositoryRoot.appendingPathComponent("Resources/starkbar-forward-event.sh")
}
