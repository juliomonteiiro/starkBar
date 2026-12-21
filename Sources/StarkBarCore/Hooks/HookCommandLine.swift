import Foundation

struct HookCommandLine: Equatable {
    static let failureStatus: Int32 = 1

    struct Result: Equatable {
        var status: Int32
        var standardOutput: [String]
        var standardError: [String]
    }

    var preview: Bool
    var install: Bool
    var uninstall: Bool

    init(preview: Bool, install: Bool, uninstall: Bool) {
        self.preview = preview
        self.install = install
        self.uninstall = uninstall
    }

    init(configuration: AppConfiguration) {
        self.init(
            preview: configuration.previewHooks,
            install: configuration.installHooks,
            uninstall: configuration.uninstallHooks
        )
    }

    static func manager(
        for configuration: AppConfiguration,
        port: Int,
        fallback: HookConfigurationManager
    ) -> HookConfigurationManager {
        guard configuration.hookCommandRequested, let home = configuration.homeDirectoryOverride else {
            return fallback
        }
        return HookConfigurationManager(homeDirectory: home, port: port)
    }

    func run(manager: HookConfigurationManager) -> Result {
        var output: [String] = []
        do {
            if preview {
                output.append(manager.preview().summary)
            }
            if install {
                output.append(manager.preview().summary)
                try manager.install()
                output.append("Hooks instalados.")
            }
            if uninstall {
                try manager.uninstallEverything(for: AgentCatalog.installableSourceSet)
                output.append("Hooks removidos.")
            }
        } catch {
            return Result(
                status: Self.failureStatus,
                standardOutput: output,
                standardError: ["Falha na configuração de hooks: \(error.localizedDescription)"]
            )
        }
        return Result(status: 0, standardOutput: output, standardError: [])
    }
}
