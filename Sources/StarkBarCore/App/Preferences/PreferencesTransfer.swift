import Foundation

enum PreferencesTransfer {
    static let suggestedFileName = "StarkBar-Configuracoes.json"

    struct PortChange: Equatable {
        var from: UInt16
        var to: UInt16
    }

    static func export(_ preferences: StarkBarPreferences, to url: URL, exportedAt: Date = Date()) throws {
        let data = try PreferencesArchive.encode(preferences, exportedAt: exportedAt)
        try data.write(to: url, options: .atomic)
    }

    static func load(from url: URL) throws -> StarkBarPreferences {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= PreferencesArchive.maximumByteCount else {
            throw PreferencesArchiveError.tooLarge(byteCount: size)
        }
        return try PreferencesArchive.decode(Data(contentsOf: url))
    }

    static func portChange(current: StarkBarPreferences, imported: StarkBarPreferences) -> PortChange? {
        current.serverPort == imported.serverPort ? nil : PortChange(from: current.serverPort, to: imported.serverPort)
    }
}
