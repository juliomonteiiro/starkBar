import CryptoKit
import Foundation
@testable import StarkBarCore

struct RealStateFingerprint: Equatable {
    var claudeSettingsHasStarkBarMarks: Bool?
    var cursorHooksHasStarkBarMarks: Bool?
    var forwarderScriptDigest: String?
    var backupFiles: [String]
    var preferencesDigest: String?

    static let baseline = RealStateFingerprint.capture()

    static func capture() -> RealStateFingerprint {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return RealStateFingerprint(
            claudeSettingsHasStarkBarMarks: marks(at: home.appendingPathComponent(".claude/settings.json")),
            cursorHooksHasStarkBarMarks: marks(at: home.appendingPathComponent(".cursor/hooks.json")),
            forwarderScriptDigest: digest(of: home.appendingPathComponent(".cursor/hooks/starkbar-forward-event.sh")),
            backupFiles: ((try? FileManager.default.contentsOfDirectory(
                atPath: home.appendingPathComponent("Library/Application Support/StarkBar/backups").path
            )) ?? []).sorted(),
            preferencesDigest: UserDefaults(suiteName: PreferencesStore.suiteName)
                .flatMap { $0.data(forKey: PreferencesStore.storageKey) }
                .map(hex)
        )
    }

    private static func marks(at url: URL) -> Bool? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        return ["X-StarkBar-Hook", "starkbar-forward-event", "X-Jarvis-Hook", "jarvis-forward-event"].contains { text.contains($0) }
    }

    private static func digest(of url: URL) -> String? {
        (try? Data(contentsOf: url)).map(hex)
    }

    private static func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
