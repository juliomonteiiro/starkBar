import Foundation

enum HookConfigurationError: Error, Equatable, LocalizedError {
    case invalidJSON(String)
    case unreadable(String)
    case unexpectedStructure(String)
    case forwarderMissing
    case notSupportedYet(String)

    var errorDescription: String? {
        switch self {
        case .invalidJSON(let path):
            return "O arquivo \(path) não contém um objeto JSON válido. Nada foi alterado; corrija o arquivo e tente de novo."
        case .unreadable(let path):
            return "Não foi possível ler \(path). Nada foi alterado."
        case .unexpectedStructure(let path):
            return "O campo \"hooks\" de \(path) tem um formato inesperado. Nada foi alterado."
        case .forwarderMissing:
            return "O encaminhador de eventos não foi encontrado no pacote do aplicativo."
        case .notSupportedYet(let product):
            return Strings.Agents.installerNotSupportedYet(product: product)
        }
    }
}

struct HookTarget {
    let backupName: String
    let url: URL
    let events: [String]
    let expectedElement: [String: Any]
    let containsOurs: (_ element: [String: Any], _ includeLegacy: Bool) -> Bool
    let strippingOurs: (_ element: [String: Any]) -> [String: Any]?

    func isInstalled(in root: [String: Any]) -> Bool {
        guard let hooks = root["hooks"] as? [String: Any] else {
            return false
        }
        return events.allSatisfy { event in
            (hooks[event] as? [[String: Any]])?.contains { containsOurs($0, false) } == true
        }
    }

    func hasOurs(in root: [String: Any]) -> Bool {
        guard let hooks = root["hooks"] as? [String: Any] else {
            return false
        }
        return hooks.values.contains { value in
            (value as? [[String: Any]])?.contains { containsOurs($0, true) } == true
        }
    }

    func isUpToDate(in root: [String: Any]) -> Bool {
        guard let hooks = root["hooks"] as? [String: Any] else {
            return false
        }
        return events.allSatisfy { event in
            guard let elements = hooks[event] as? [[String: Any]] else {
                return false
            }
            let ours = elements.filter { containsOurs($0, true) }
            return ours.count == 1 && matchesExpected(ours[0])
        }
    }

    func adding(to root: [String: Any]) throws -> [String: Any] {
        var root = root
        var hooks = try hooksDictionary(in: root)
        for event in events {
            var elements: [[String: Any]] = []
            if let raw = hooks[event] {
                guard let typed = raw as? [[String: Any]] else {
                    throw HookConfigurationError.unexpectedStructure(url.path)
                }
                elements = typed
            }
            let ours = elements.filter { containsOurs($0, true) }
            if ours.count == 1, matchesExpected(ours[0]) {
                continue
            }
            elements = elements.compactMap(strippingOurs)
            elements.append(expectedElement)
            hooks[event] = elements
        }
        root["hooks"] = hooks
        return root
    }

    func removing(from root: [String: Any]) -> [String: Any] {
        guard var hooks = root["hooks"] as? [String: Any] else {
            return root
        }
        var changed = false
        for (event, raw) in hooks {
            guard let elements = raw as? [[String: Any]], elements.contains(where: { containsOurs($0, true) }) else {
                continue
            }
            let remaining = elements.compactMap(strippingOurs)
            hooks[event] = remaining.isEmpty ? nil : remaining
            changed = true
        }
        guard changed else {
            return root
        }
        var root = root
        root["hooks"] = hooks.isEmpty ? nil : hooks
        return root
    }

    private func matchesExpected(_ element: [String: Any]) -> Bool {
        NSDictionary(dictionary: element).isEqual(to: expectedElement)
    }

    private func hooksDictionary(in root: [String: Any]) throws -> [String: Any] {
        guard let raw = root["hooks"] else {
            return [:]
        }
        guard let hooks = raw as? [String: Any] else {
            throw HookConfigurationError.unexpectedStructure(url.path)
        }
        return hooks
    }
}
