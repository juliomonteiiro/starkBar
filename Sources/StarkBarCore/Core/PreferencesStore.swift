import Foundation

final class PreferencesStore: @unchecked Sendable {
    static let suiteName = "com.starkbar.app.preferences"
    static let storageKey = "preferences"
    static let corruptedStorageKey = "preferences.corrupted"

    private let defaults: UserDefaults

    init(defaults: UserDefaults? = UserDefaults(suiteName: PreferencesStore.suiteName)) {
        self.defaults = defaults ?? .standard
    }

    func load() -> StarkBarPreferences {
        guard let raw = defaults.object(forKey: Self.storageKey) else {
            return .standard
        }
        guard let data = raw as? Data else {
            quarantine(raw, reason: "o valor salvo não é um bloco de dados")
            return .standard
        }
        do {
            let decoded = try JSONDecoder().decode(StarkBarPreferences.self, from: data)
            if decoded.schemaVersion > StarkBarPreferences.currentSchemaVersion {
                quarantine(data, reason: "formato \(decoded.schemaVersion) mais novo que o suportado (\(StarkBarPreferences.currentSchemaVersion))")
            }
            return migrated(decoded).sanitized()
        } catch {
            quarantine(data, reason: "\(error)")
            return .standard
        }
    }

    private func migrated(_ decoded: StarkBarPreferences) -> StarkBarPreferences {
        guard decoded.schemaVersion < StarkBarPreferences.onboardingIntroducedInSchemaVersion else {
            return decoded
        }
        var result = decoded
        result.hasCompletedOnboarding = true
        return result
    }

    private func quarantine(_ raw: Any, reason: String) {
        defaults.set(raw, forKey: Self.corruptedStorageKey)
        Logger.warning("Preferências ilegíveis ou de formato desconhecido; usando o que foi possível ler. Cópia mantida em \(Self.corruptedStorageKey). Motivo: \(reason)")
    }

    func erase() {
        defaults.removeObject(forKey: Self.storageKey)
        defaults.removeObject(forKey: Self.corruptedStorageKey)
    }

    func save(_ preferences: StarkBarPreferences) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(preferences.sanitized()) else {
            Logger.warning("Não foi possível gravar as preferências.")
            return
        }
        defaults.set(data, forKey: Self.storageKey)
    }
}
