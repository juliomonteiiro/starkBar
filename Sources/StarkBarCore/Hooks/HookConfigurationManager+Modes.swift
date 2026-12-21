import Foundation

extension HookConfigurationManager {
    func modeInstaller(for source: AgentSource, mode: IntegrationMode) -> (any AgentModeInstaller)? {
        AgentCatalog.adapter(for: source).customModeInstaller(
            for: mode,
            in: AgentInstallContext(homeDirectory: homeDirectory, port: port)
        )
    }

    func integrationState(for source: AgentSource, mode: IntegrationMode) -> IntegrationInstallState {
        if let installer = modeInstaller(for: source, mode: mode) {
            return installer.state(bundledForwarder: try? bundledForwarderData())
        }
        guard installation(for: source, mode: mode, alternativeCommand: nil) != nil else {
            return .notInstalled
        }
        let hooks = hooksOnlyStatus(for: source)
        if hooks.isOutdated {
            return .outdated
        }
        return hooks.isInstalled ? .installed : .notInstalled
    }

    func installedMode(for source: AgentSource) -> IntegrationMode? {
        let supported = AgentCatalog.adapter(for: source).supportedModes
        for mode in [IntegrationMode.cliHooks, .alternativeCommand] where supported.contains(mode) {
            switch integrationState(for: source, mode: mode) {
            case .installed, .outdated:
                return mode
            case .notInstalled, .conflict:
                continue
            }
        }
        return nil
    }

    func modePreview(for source: AgentSource, mode: IntegrationMode) -> String {
        let product = AgentCatalog.productName(for: source)
        switch mode {
        case .cliHooks:
            guard let installation = installation(for: source, mode: .cliHooks) else {
                return Strings.Agents.previewUnavailable(product: product)
            }
            return installation.previewBlock(integrationState(for: source, mode: .cliHooks) == .installed)
        case .alternativeCommand:
            return modeInstaller(for: source, mode: .alternativeCommand)?.previewBlock()
                ?? Strings.IntegrationModes.previewUnsupported(product: product, mode: mode)
        case .manual:
            return Strings.IntegrationModes.previewManual(product: product)
        case .ideExtension:
            return Strings.IntegrationModes.previewUnsupported(product: product, mode: mode)
        }
    }

    func uninstallEverything(for sources: Set<AgentSource>) throws {
        for source in AgentCatalog.hookSources.filter(sources.contains) {
            try modeInstaller(for: source, mode: .alternativeCommand)?.uninstall()
        }
        try uninstall(targets: sources)
    }

    func activate(_ mode: IntegrationMode, for source: AgentSource) throws {
        let previous = installedMode(for: source)
        do {
            try apply(mode, for: source)
        } catch {
            if let previous, previous != mode {
                try? apply(previous, for: source)
            }
            throw error
        }
    }

    private func apply(_ mode: IntegrationMode, for source: AgentSource) throws {
        let adapter = AgentCatalog.adapter(for: source)
        guard adapter.supportedModes.contains(mode) else {
            throw CodexIntegrationError.unsupportedMode(mode)
        }
        let notify = modeInstaller(for: source, mode: .alternativeCommand)
        switch mode {
        case .cliHooks:
            try install(targets: [source])
            try notify?.uninstall()
        case .alternativeCommand:
            guard let notify else {
                throw CodexIntegrationError.unsupportedMode(mode)
            }
            try notify.preflight()
            let forwarderData = try bundledForwarderData()
            try uninstall(targets: [source])
            try notify.install(forwarderData: forwarderData)
        case .manual, .ideExtension:
            try uninstall(targets: [source])
            try notify?.uninstall()
        }
    }
}
