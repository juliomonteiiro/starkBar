import Foundation

enum CodexIntegrationError: Error, Equatable, LocalizedError {
    case notifyConflict(program: String)
    case configurationUnreadable(String)
    case unsupportedMode(IntegrationMode)
    case forwarderMissing

    var errorDescription: String? {
        switch self {
        case .notifyConflict(let program):
            return Strings.Codex.notifyConflict(program: program)
        case .configurationUnreadable(let path):
            return Strings.Codex.configurationUnreadable(path: path)
        case .unsupportedMode(let mode):
            return Strings.Codex.unsupportedMode(mode.rawValue)
        case .forwarderMissing:
            return Strings.Codex.forwarderMissing
        }
    }
}

struct CodexNotifyInstaller: AgentModeInstaller {
    let mode = IntegrationMode.alternativeCommand
    let homeDirectory: URL
    let port: Int
    let backupLimit: Int

    private var fileManager: FileManager { .default }

    init(homeDirectory: URL, port: Int, backupLimit: Int = HookBackupStore.defaultLimit) {
        self.homeDirectory = homeDirectory
        self.port = port
        self.backupLimit = backupLimit
    }

    var configurationURL: URL {
        CodexAdapter.configTomlURL(in: homeDirectory)
    }

    var scriptURL: URL {
        CodexAdapter.forwarderScriptURL(in: homeDirectory)
    }

    var backupDirectory: URL {
        homeDirectory.appendingPathComponent("Library/Application Support/StarkBar/backups")
    }

    var expectedCommand: [String] {
        let script = scriptURL.path
        if port == Int(AppConfiguration.defaultServerPort) {
            return [script, "codex", "--notify"]
        }
        return ["/usr/bin/env", "\(HookEntryCatalog.portVariable)=\(port)", script, "codex", "--notify"]
    }

    func state(bundledForwarder: Data?) -> IntegrationInstallState {
        guard let document = try? loadDocument().document, let assignment = document.notifyAssignment else {
            return .notInstalled
        }
        guard Self.isOurs(assignment) else {
            return .conflict(existingProgram: Self.programName(of: assignment))
        }
        let scriptOK = fileManager.isExecutableFile(atPath: scriptURL.path)
            && (bundledForwarder == nil || (try? Data(contentsOf: scriptURL)) == bundledForwarder)
        let commandOK = assignment.command == expectedCommand && assignment.hasOwnershipMarker
        return commandOK && scriptOK ? .installed : .outdated
    }

    func preflight() throws {
        let loaded = try loadDocument()
        if let assignment = loaded.document.notifyAssignment, !Self.isOurs(assignment) {
            throw CodexIntegrationError.notifyConflict(program: Self.programName(of: assignment))
        }
    }

    func install(forwarderData: Data) throws {
        let loaded = try loadDocument()
        let document = loaded.document
        let newText: String
        if let assignment = document.notifyAssignment {
            guard Self.isOurs(assignment) else {
                throw CodexIntegrationError.notifyConflict(program: Self.programName(of: assignment))
            }
            let upToDate = assignment.command == expectedCommand && assignment.hasOwnershipMarker
            newText = upToDate ? document.text : document.replacing(assignment, with: expectedCommand)
        } else {
            newText = document.inserting(command: expectedCommand)
        }

        let scriptSnapshot = try writeScript(forwarderData)
        do {
            if newText != document.text || loaded.data == nil {
                try writeConfiguration(newText, replacing: loaded)
            }
        } catch {
            restore(scriptSnapshot)
            throw error
        }
    }

    func uninstall() throws {
        let loaded = try loadDocument()
        if let assignment = loaded.document.notifyAssignment, Self.isOurs(assignment) {
            try writeConfiguration(loaded.document.removing(assignment), replacing: loaded)
        }
        if !hooksJSONReferencesForwarder() {
            try? fileManager.removeItem(at: scriptURL)
        }
    }

    func previewBlock() -> String {
        """
        Codex (modo notify): \(configurationURL.path)
        - adicionar a chave notify de propriedade do Stark Bar (nunca sobrescreve notify de terceiros)
        - script: \(scriptURL.path)
        - \(Strings.Codex.notifyLimitation)
        """
    }

    private struct LoadedConfiguration {
        var url: URL
        var data: Data?
        var document: CodexNotifyDocument
    }

    private struct ScriptSnapshot {
        var previous: Data?
        var changed: Bool
    }

    private static func isOurs(_ assignment: CodexNotifyDocument.Assignment) -> Bool {
        guard let command = assignment.command else {
            return false
        }
        return command.contains { $0.hasSuffix("/\(HookEntryCatalog.codexForwarderFileName)") }
    }

    private static func programName(of assignment: CodexNotifyDocument.Assignment) -> String {
        guard let program = assignment.command?.first else {
            return "?"
        }
        return URL(fileURLWithPath: program).lastPathComponent
    }

    private func loadDocument() throws -> LoadedConfiguration {
        let resolved = configurationURL.resolvingSymlinksInPath()
        guard fileManager.fileExists(atPath: resolved.path) else {
            return LoadedConfiguration(url: resolved, data: nil, document: try parse("", path: resolved.path))
        }
        guard let data = try? Data(contentsOf: resolved), let text = String(data: data, encoding: .utf8) else {
            throw CodexIntegrationError.configurationUnreadable(configurationURL.path)
        }
        return LoadedConfiguration(url: resolved, data: data, document: try parse(text, path: resolved.path))
    }

    private func parse(_ text: String, path: String) throws -> CodexNotifyDocument {
        do {
            let document = try CodexNotifyDocument(text: text)
            guard document.assignments.count <= 1 else {
                throw CodexIntegrationError.configurationUnreadable(path)
            }
            return document
        } catch let error as CodexIntegrationError {
            throw error
        } catch {
            throw CodexIntegrationError.configurationUnreadable(path)
        }
    }

    private func hooksJSONReferencesForwarder() -> Bool {
        let url = CodexAdapter.configurationURL(in: homeDirectory).resolvingSymlinksInPath()
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        return HookEntryCatalog(port: port).codexTarget(url: url).hasOurs(in: root)
    }

    private func writeScript(_ data: Data) throws -> ScriptSnapshot {
        let previous = try? Data(contentsOf: scriptURL)
        if previous == data, fileManager.isExecutableFile(atPath: scriptURL.path) {
            return ScriptSnapshot(previous: previous, changed: false)
        }
        try fileManager.createDirectory(at: scriptURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: scriptURL, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        return ScriptSnapshot(previous: previous, changed: true)
    }

    private func restore(_ snapshot: ScriptSnapshot) {
        guard snapshot.changed else {
            return
        }
        if let previous = snapshot.previous {
            try? previous.write(to: scriptURL, options: .atomic)
            try? fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        } else {
            try? fileManager.removeItem(at: scriptURL)
        }
    }

    private func writeConfiguration(_ text: String, replacing loaded: LoadedConfiguration) throws {
        let backup = try loaded.data.map(backUp)
        let permissions = (try? fileManager.attributesOfItem(atPath: loaded.url.path))?[.posixPermissions]
        do {
            try fileManager.createDirectory(at: loaded.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: loaded.url, options: .atomic)
            try fileManager.setAttributes([.posixPermissions: permissions ?? 0o600], ofItemAtPath: loaded.url.path)
            let written = try String(contentsOf: loaded.url, encoding: .utf8)
            _ = try parse(written, path: loaded.url.path)
        } catch {
            if let backup, let original = try? Data(contentsOf: backup) {
                try? original.write(to: loaded.url, options: .atomic)
                if let permissions {
                    try? fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: loaded.url.path)
                }
            } else if loaded.data == nil {
                try? fileManager.removeItem(at: loaded.url)
            }
            throw error
        }
    }

    private func backUp(_ data: Data) throws -> URL {
        try fileManager.createDirectory(
            at: backupDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let stamp = Self.stampFormatter.string(from: Date())
        let destination = backupDirectory.appendingPathComponent("codex-config-\(stamp)-\(UUID().uuidString.prefix(8)).toml")
        guard fileManager.createFile(atPath: destination.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CodexIntegrationError.configurationUnreadable(destination.path)
        }
        pruneBackups()
        return destination
    }

    private func pruneBackups() {
        guard let files = try? fileManager.contentsOfDirectory(atPath: backupDirectory.path) else {
            return
        }
        let matching = files.filter { $0.hasPrefix("codex-config-") && $0.hasSuffix(".toml") }.sorted()
        for stale in matching.dropLast(max(backupLimit, 1)) {
            try? fileManager.removeItem(at: backupDirectory.appendingPathComponent(stale))
        }
    }

    private static var stampFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmssSSS"
        return formatter
    }
}
