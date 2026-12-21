import Foundation

struct HookInstallPreview: Equatable {
    var statuses: [HookTargetStatus]
    var summary: String

    init(statuses: [HookTargetStatus], summary: String) {
        self.statuses = statuses
        self.summary = summary
    }

    init(
        claudeSettingsPath: String,
        cursorHooksPath: String,
        cursorScriptPath: String,
        claudeAlreadyInstalled: Bool,
        cursorAlreadyInstalled: Bool,
        claudeOutdated: Bool,
        cursorOutdated: Bool,
        summary: String
    ) {
        self.init(
            statuses: [
                HookTargetStatus(
                    target: .claudeCode,
                    isInstalled: claudeAlreadyInstalled,
                    isOutdated: claudeOutdated,
                    configurationPath: claudeSettingsPath,
                    forwarderPath: nil,
                    installedForwarderVersion: nil,
                    bundledForwarderVersion: nil
                ),
                HookTargetStatus(
                    target: .cursor,
                    isInstalled: cursorAlreadyInstalled,
                    isOutdated: cursorOutdated,
                    configurationPath: cursorHooksPath,
                    forwarderPath: cursorScriptPath,
                    installedForwarderVersion: nil,
                    bundledForwarderVersion: nil
                )
            ],
            summary: summary
        )
    }

    func status(for source: AgentSource) -> HookTargetStatus? {
        statuses.first { $0.target == source }
    }

    var needsReinstall: Bool {
        statuses.contains(where: \.isOutdated)
    }

    var claudeSettingsPath: String { status(for: .claudeCode)?.configurationPath ?? "" }
    var cursorHooksPath: String { status(for: .cursor)?.configurationPath ?? "" }
    var cursorScriptPath: String { status(for: .cursor)?.forwarderPath ?? "" }
    var claudeAlreadyInstalled: Bool { status(for: .claudeCode)?.isInstalled ?? false }
    var cursorAlreadyInstalled: Bool { status(for: .cursor)?.isInstalled ?? false }
    var claudeOutdated: Bool { status(for: .claudeCode)?.isOutdated ?? false }
    var cursorOutdated: Bool { status(for: .cursor)?.isOutdated ?? false }
}

final class HookConfigurationManager {
    static let marker = HookEntryCatalog.marker
    static let forwarderName = HookEntryCatalog.forwarderName

    private struct LoadedConfig {
        let url: URL
        let data: Data?
        let root: [String: Any]
    }

    private struct PendingWrite {
        let loaded: LoadedConfig
        let root: [String: Any]
        let backupName: String
    }

    private struct AppliedWrite {
        let url: URL
        let backup: URL?
        let permissions: Any?
    }

    private struct ScriptSnapshot {
        let url: URL
        let previous: Data?
        let changed: Bool
    }

    let fileManager: FileManager
    let homeDirectory: URL
    let port: Int
    let bundledForwarder: URL?
    let backups: HookBackupStore

    init(
        fileManager: FileManager = .default,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        port: Int = Int(AppConfiguration.defaultServerPort),
        bundledForwarder: URL? = HookConfigurationManager.defaultForwarderURL(),
        backupLimit: Int = HookBackupStore.defaultLimit
    ) {
        self.fileManager = fileManager
        self.homeDirectory = homeDirectory
        self.port = port
        self.bundledForwarder = bundledForwarder
        backups = HookBackupStore(
            directory: homeDirectory.appendingPathComponent("Library/Application Support/StarkBar/backups"),
            limit: backupLimit,
            fileManager: fileManager
        )
    }

    var claudeSettingsURL: URL {
        ClaudeCodeAdapter.configurationURL(in: homeDirectory)
    }

    var cursorHooksURL: URL {
        CursorAdapter.configurationURL(in: homeDirectory)
    }

    var cursorScriptURL: URL {
        CursorAdapter.forwarderScriptURL(in: homeDirectory)
    }

    var backupDirectory: URL {
        backups.directory
    }

    static func defaultForwarderURL() -> URL? {
        if let bundled = Bundle.main.url(forResource: forwarderName, withExtension: "sh") {
            return bundled
        }
        #if DEBUG
        let local = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/\(forwarderName).sh")
        return FileManager.default.fileExists(atPath: local.path) ? local : nil
        #else
        return nil
        #endif
    }

    func installation(for source: AgentSource) -> AgentInstallation? {
        AgentCatalog.adapter(for: source).installation(in: AgentInstallContext(homeDirectory: homeDirectory, port: port))
    }

    func installation(for source: AgentSource, mode: IntegrationMode, alternativeCommand: String? = nil) -> AgentInstallation? {
        let context = AgentInstallContext(homeDirectory: homeDirectory, port: port, alternativeCommand: alternativeCommand)
        return AgentCatalog.adapter(for: source).installation(for: mode, in: context)
    }

    func preview() -> HookInstallPreview {
        HookInstallPreview(
            statuses: AgentCatalog.hookSources.map(status(for:)),
            summary: previewSummary(for: AgentCatalog.installableSourceSet)
        )
    }

    func previewSummary(for targets: Set<AgentSource>) -> String {
        let ordered = AgentCatalog.hookSources.filter(targets.contains)
        let blocks = ordered.map { source -> String in
            guard let installation = installation(for: source) else {
                return Strings.Agents.previewUnavailable(product: AgentCatalog.productName(for: source))
            }
            return installation.previewBlock(isInstalled(installation))
        }
        var summary = blocks.joined(separator: "\n\n")
        if ordered.contains(where: { status(for: $0).isOutdated }) {
            summary += "\n\nAtenção: a instalação atual está desatualizada (porta ou encaminhador). Reinstale os hooks."
        }
        return summary
    }

    func status(for source: AgentSource) -> HookTargetStatus {
        var status = hooksOnlyStatus(for: source)
        guard status.isAvailable, let notify = modeInstaller(for: source, mode: .alternativeCommand) else {
            return status
        }
        switch notify.state(bundledForwarder: try? bundledForwarderData()) {
        case .installed:
            status.isInstalled = true
        case .outdated:
            status.isInstalled = true
            status.isOutdated = true
        case .notInstalled, .conflict:
            break
        }
        return status
    }

    func hooksOnlyStatus(for source: AgentSource) -> HookTargetStatus {
        guard let installation = installation(for: source) else {
            return HookTargetStatus(
                target: source,
                isInstalled: false,
                isOutdated: false,
                configurationPath: "",
                forwarderPath: nil,
                installedForwarderVersion: nil,
                bundledForwarderVersion: nil,
                isAvailable: false
            )
        }
        let forwarder = installation.forwarder
        return HookTargetStatus(
            target: source,
            isInstalled: isInstalled(installation),
            isOutdated: isOutdated(installation),
            configurationPath: installation.configurationURL.path,
            forwarderPath: forwarder?.scriptURL.path,
            installedForwarderVersion: forwarder.flatMap { (try? Data(contentsOf: $0.scriptURL)).flatMap(HookEntryCatalog.forwarderVersion(in:)) },
            bundledForwarderVersion: forwarder == nil ? nil : (try? bundledForwarderData()).flatMap(HookEntryCatalog.forwarderVersion(in:))
        )
    }

    func claudeHooksInstalled() -> Bool {
        status(for: .claudeCode).isInstalled
    }

    func cursorHooksInstalled() -> Bool {
        status(for: .cursor).isInstalled
    }

    var needsReinstall: Bool {
        AgentCatalog.hookSources.contains { status(for: $0).isOutdated }
    }

    private func isInstalled(_ installation: AgentInstallation) -> Bool {
        guard let loaded = try? load(installation.configurationURL) else {
            return false
        }
        return installation.target.isInstalled(in: loaded.root) && installation.forwarder.map(forwarderIsExecutable) != false
    }

    private func isOutdated(_ installation: AgentInstallation) -> Bool {
        guard let loaded = try? load(installation.configurationURL), installation.target.hasOurs(in: loaded.root) else {
            return false
        }
        return !installation.target.isUpToDate(in: loaded.root) || installation.forwarder.map { !forwarderMatchesBundle($0) } == true
    }

    func install(targets: Set<AgentSource> = AgentCatalog.installableSourceSet) throws {
        let installations = try orderedInstallations(for: targets)
        guard !installations.isEmpty else {
            return
        }
        let forwarders = installations.compactMap(\.forwarder)
        let forwarderData = forwarders.isEmpty ? nil : try bundledForwarderData()
        let loaded = try installations.map { ($0, try load($0.configurationURL)) }

        var writes: [PendingWrite] = []
        for (installation, config) in loaded {
            let root = installation.prepareRoot(try installation.target.adding(to: config.root))
            writes.append(PendingWrite(loaded: config, root: root, backupName: installation.backupName))
        }

        var scripts: [ScriptSnapshot] = []
        if let forwarderData {
            do {
                for forwarder in forwarders {
                    scripts.append(try writeForwarderScript(forwarderData, to: forwarder.scriptURL))
                }
            } catch {
                scripts.forEach(restoreForwarderScript)
                throw error
            }
        }
        do {
            try commit(writes)
        } catch {
            scripts.forEach(restoreForwarderScript)
            throw error
        }

        for legacy in forwarders.compactMap(\.legacyScriptURL) where fileManager.fileExists(atPath: legacy.path) {
            try fileManager.removeItem(at: legacy)
        }
    }

    func uninstall(targets: Set<AgentSource> = AgentCatalog.installableSourceSet) throws {
        let installations = try orderedInstallations(for: targets)
        guard !installations.isEmpty else {
            return
        }
        var writes: [PendingWrite] = []
        for installation in installations {
            let config = try load(installation.configurationURL)
            writes.append(PendingWrite(
                loaded: config,
                root: installation.target.removing(from: config.root),
                backupName: installation.backupName + "-uninstall"
            ))
        }
        try commit(writes)
        for forwarder in installations.compactMap(\.forwarder) {
            try removeForwarderScripts(forwarder)
        }
    }

    private func orderedInstallations(for targets: Set<AgentSource>) throws -> [AgentInstallation] {
        try AgentCatalog.hookSources.filter(targets.contains).map { source in
            guard let installation = installation(for: source) else {
                throw HookConfigurationError.notSupportedYet(AgentCatalog.productName(for: source))
            }
            return installation
        }
    }

    private func forwarderIsExecutable(_ forwarder: ForwarderPlacement) -> Bool {
        fileManager.isExecutableFile(atPath: forwarder.scriptURL.path)
    }

    private func forwarderMatchesBundle(_ forwarder: ForwarderPlacement) -> Bool {
        guard let expected = try? bundledForwarderData(), let installed = try? Data(contentsOf: forwarder.scriptURL) else {
            return false
        }
        let legacyAbsent = forwarder.legacyScriptURL.map { !fileManager.fileExists(atPath: $0.path) } ?? true
        return expected == installed && forwarderIsExecutable(forwarder) && legacyAbsent
    }

    func bundledForwarderData() throws -> Data {
        guard let bundledForwarder, fileManager.isReadableFile(atPath: bundledForwarder.path),
              let data = try? Data(contentsOf: bundledForwarder), !data.isEmpty else {
            throw HookConfigurationError.forwarderMissing
        }
        return data
    }

    private func writeForwarderScript(_ data: Data, to destination: URL) throws -> ScriptSnapshot {
        let previous = try? Data(contentsOf: destination)
        if previous == data, fileManager.isExecutableFile(atPath: destination.path) {
            return ScriptSnapshot(url: destination, previous: previous, changed: false)
        }
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: destination, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
        return ScriptSnapshot(url: destination, previous: previous, changed: true)
    }

    private func restoreForwarderScript(_ snapshot: ScriptSnapshot) {
        guard snapshot.changed else {
            return
        }
        if let previous = snapshot.previous {
            try? previous.write(to: snapshot.url, options: .atomic)
            try? fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: snapshot.url.path)
        } else {
            try? fileManager.removeItem(at: snapshot.url)
        }
    }

    private func removeForwarderScripts(_ forwarder: ForwarderPlacement) throws {
        for url in [forwarder.scriptURL, forwarder.legacyScriptURL].compactMap({ $0 }) where fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }

    private func load(_ url: URL) throws -> LoadedConfig {
        let resolved = url.resolvingSymlinksInPath()
        guard fileManager.fileExists(atPath: resolved.path) else {
            return LoadedConfig(url: resolved, data: nil, root: [:])
        }
        let data: Data
        do {
            data = try Data(contentsOf: resolved)
        } catch {
            throw HookConfigurationError.unreadable(url.path)
        }
        if data.allSatisfy({ [0x20, 0x09, 0x0A, 0x0D].contains($0) }) {
            return LoadedConfig(url: resolved, data: data, root: [:])
        }
        guard let object = try? JSONSerialization.jsonObject(with: data), let root = object as? [String: Any] else {
            throw HookConfigurationError.invalidJSON(url.path)
        }
        return LoadedConfig(url: resolved, data: data, root: root)
    }

    private func commit(_ writes: [PendingWrite]) throws {
        var applied: [AppliedWrite] = []
        do {
            for write in writes where !NSDictionary(dictionary: write.loaded.root).isEqual(to: write.root) {
                applied.append(try apply(write))
            }
        } catch {
            rollback(applied)
            throw error
        }
    }

    private func apply(_ write: PendingWrite) throws -> AppliedWrite {
        guard JSONSerialization.isValidJSONObject(write.root) else {
            throw HookConfigurationError.invalidJSON(write.loaded.url.path)
        }
        let data = try JSONSerialization.data(
            withJSONObject: write.root,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        let url = write.loaded.url
        let backup = try write.loaded.data.map { try backups.backup($0, name: write.backupName) }
        let permissions = (try? fileManager.attributesOfItem(atPath: url.path))?[.posixPermissions]

        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        if let permissions {
            try? fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
        }
        return AppliedWrite(url: url, backup: backup, permissions: permissions)
    }

    private func rollback(_ applied: [AppliedWrite]) {
        for write in applied.reversed() {
            if let backup = write.backup, let original = try? Data(contentsOf: backup) {
                try? original.write(to: write.url, options: .atomic)
                if let permissions = write.permissions {
                    try? fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: write.url.path)
                }
            } else if write.backup == nil {
                try? fileManager.removeItem(at: write.url)
            }
        }
    }
}
