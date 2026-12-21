import Foundation

enum PreferencesArchiveError: Error, Equatable, LocalizedError {
    case tooLarge(byteCount: Int)
    case notAnArchive
    case missingSchemaVersion
    case futureSchema(found: Int)
    case malformed

    var errorDescription: String? {
        switch self {
        case let .tooLarge(byteCount):
            return Strings.Archive.tooLarge(byteCount: byteCount, limit: PreferencesArchive.maximumByteCount)
        case .notAnArchive:
            return Strings.Archive.notAnArchive
        case .missingSchemaVersion:
            return Strings.Archive.missingSchemaVersion
        case let .futureSchema(found):
            return Strings.Archive.futureSchema(found: found, supported: StarkBarPreferences.currentSchemaVersion)
        case .malformed:
            return Strings.Archive.malformed
        }
    }
}

enum PreferencesArchive {
    static let exporterName = "Stark Bar"
    static let maximumByteCount = 256 * 1024

    private struct Header: Decodable {
        var exportedBy: String?
        var schemaVersion: Int?
    }

    private struct Envelope: Codable {
        var schemaVersion: Int
        var exportedBy: String
        var exportedAt: Date
        var preferences: StarkBarPreferences
    }

    static func encode(_ preferences: StarkBarPreferences, exportedAt: Date = Date()) throws -> Data {
        let envelope = Envelope(
            schemaVersion: StarkBarPreferences.currentSchemaVersion,
            exportedBy: exporterName,
            exportedAt: exportedAt,
            preferences: preferences.sanitized()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(envelope)
    }

    static func decode(_ data: Data) throws -> StarkBarPreferences {
        guard data.count <= maximumByteCount else {
            throw PreferencesArchiveError.tooLarge(byteCount: data.count)
        }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.exportedBy == exporterName else {
            throw PreferencesArchiveError.notAnArchive
        }
        guard let version = header.schemaVersion, version >= 1 else {
            throw PreferencesArchiveError.missingSchemaVersion
        }
        guard version <= StarkBarPreferences.currentSchemaVersion else {
            throw PreferencesArchiveError.futureSchema(found: version)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let envelope = try? decoder.decode(Envelope.self, from: data) else {
            throw PreferencesArchiveError.malformed
        }
        return envelope.preferences.sanitized()
    }
}
