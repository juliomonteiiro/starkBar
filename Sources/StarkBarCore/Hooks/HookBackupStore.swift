import Foundation

struct HookBackupStore {
    static let defaultLimit = 10

    let directory: URL
    let limit: Int
    let fileManager: FileManager

    func backup(_ data: Data, name: String) throws -> URL {
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let destination = directory.appendingPathComponent("\(name)-\(Self.stamp())-\(Self.uniqueSuffix()).json")
        guard fileManager.createFile(atPath: destination.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw HookConfigurationError.unreadable(destination.path)
        }
        prune(name: name)
        return destination
    }

    func prune(name: String) {
        let pattern = "^\(name)-[0-9]{8}T[0-9]{9}-[0-9A-F]{8}\\.json$"
        guard let files = try? fileManager.contentsOfDirectory(atPath: directory.path) else {
            return
        }
        let matching = files.filter { $0.range(of: pattern, options: .regularExpression) != nil }.sorted()
        for stale in matching.dropLast(max(limit, 1)) {
            try? fileManager.removeItem(at: directory.appendingPathComponent(stale))
        }
    }

    private static func stamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmssSSS"
        return formatter.string(from: Date())
    }

    private static func uniqueSuffix() -> String {
        String(UUID().uuidString.prefix(8))
    }
}
