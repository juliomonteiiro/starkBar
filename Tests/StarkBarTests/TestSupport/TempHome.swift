import XCTest
@testable import StarkBarCore

enum TempHome {
    static func make(for testCase: XCTestCase) throws -> URL {
        _ = RealStateFingerprint.baseline
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("starkbar-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        testCase.addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    static func unusedURL(named name: String = "home") -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("starkbar-unused-\(name)-\(UUID().uuidString)", isDirectory: true)
    }

    static func makeManager(home: URL, port: Int = 53_777, backupLimit: Int = 10) -> HookConfigurationManager {
        HookConfigurationManager(homeDirectory: home, port: port, bundledForwarder: TestPaths.forwarderURL, backupLimit: backupLimit)
    }

    static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    static func readObject(_ url: URL) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    static func backups(in manager: HookConfigurationManager, prefix: String) -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: manager.backupDirectory.path)) ?? []
        return files.filter { $0.hasPrefix(prefix) }.sorted()
    }
}
