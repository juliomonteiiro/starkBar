import XCTest

enum TestDefaults {
    private static let prefix = "starkbar.tests."

    static func make(for testCase: XCTestCase) -> UserDefaults {
        _ = RealStateFingerprint.baseline
        let suite = makeSuiteName()
        guard let defaults = UserDefaults(suiteName: suite) else {
            preconditionFailure("não foi possível criar a suíte \(suite)")
        }
        testCase.addTeardownBlock {
            dispose(suite: suite)
        }
        return defaults
    }

    static func makeSuiteName() -> String {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("starkbar-tests-defaults-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("\(prefix)\(UUID().uuidString)").path
    }

    static func dispose(suite: String) {
        guard URL(fileURLWithPath: suite).lastPathComponent.hasPrefix(prefix) else {
            return
        }
        let defaults = UserDefaults(suiteName: suite)
        defaults?.removePersistentDomain(forName: suite)
        defaults?.synchronize()
        if suite.hasPrefix("/") {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: suite).deletingLastPathComponent())
        } else {
            try? FileManager.default.removeItem(at: plistURL(suite: suite))
        }
    }

    static func plistURL(suite: String) -> URL {
        if suite.hasPrefix("/") {
            return URL(fileURLWithPath: suite + ".plist")
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/\(suite).plist")
    }
}
