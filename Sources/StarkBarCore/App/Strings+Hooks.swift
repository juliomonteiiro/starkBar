import Foundation

extension Strings {
    enum Hooks {
        static let claudeCode = "Claude Code"
        static let cursor = "Cursor"
        static let installed = "Instalado"
        static let notInstalled = "Não instalado"
        static let outdated = "Desatualizado"
        static let statusTitle = "Estado"
        static let pathTitle = "Arquivo de configuração"
        static let forwarderTitle = "Encaminhador"
        static let actionsTitle = "Ações"
        static let previewButton = "Pré-visualizar…"
        static let install = "Instalar…"
        static let reinstall = "Reinstalar…"
        static let uninstall = "Remover…"
        static let installConfirmTitle = "Instalar as integrações de todos os agentes?"
        static let installConfirmAction = "Instalar"
        static let uninstallConfirmTitle = "Remover as integrações do Stark Bar?"
        static let uninstallConfirmAction = "Remover"
        static let previewTitle = "Pré-visualização dos hooks"
        static let installedTitle = "Hooks instalados"
        static let uninstalledTitle = "Hooks removidos"
        static let installFailure = "Falha ao instalar hooks"
        static let uninstallFailure = "Falha ao remover hooks"
        static let neverAutomatic = "Nada é alterado sem a sua confirmação. Você vê o que será mudado antes de aceitar."
        static let outdatedDetail = "A porta ou o encaminhador não correspondem ao esperado. Reinstale para atualizar."

        static func name(for target: AgentSource) -> String {
            AgentCatalog.productName(for: target)
        }

        static func names(for targets: Set<AgentSource>) -> String {
            let names = AgentCatalog.hookSources.filter(targets.contains).map(name(for:))
            guard let last = names.last, names.count > 1 else {
                return names.first ?? ""
            }
            return names.dropLast().joined(separator: ", ") + " e " + last
        }

        static func previewTitle(for target: AgentSource) -> String {
            "\(previewTitle): \(name(for: target))"
        }

        static func forwarderDetail(for status: HookTargetStatus) -> String {
            guard status.forwarderPath != nil else {
                return "Hook HTTP direto, sem encaminhador. O evento Interrupt (Esc) exige Claude Code \(HookEntryCatalog.claudeInterruptMinimumVersion) ou superior."
            }
            let bundled = status.bundledForwarderVersion
            switch (status.installedForwarderVersion, bundled) {
            case let (installed?, bundled?) where installed == bundled:
                return "Versão \(installed) instalada, igual à do pacote."
            case let (installed?, bundled?):
                return "Versão \(installed) instalada; o pacote traz a \(bundled)."
            case let (installed?, nil):
                return "Versão \(installed) instalada."
            case let (nil, bundled?):
                return "Sem encaminhador atual instalado (ausente ou cópia antiga). O pacote traz a versão \(bundled)."
            case (nil, nil):
                return "Sem encaminhador instalado."
            }
        }

        static func actionsDetail(agent: String) -> String {
            "Instala ou remove só a integração de \(agent), conforme o modo escolhido."
        }

        static func modeDetail(_ summary: IntegrationSummary) -> String {
            let version = Strings.Integration.versionValue(summary.testedVersion)
            return "\(summary.modeName) · \(summary.route) · \(version) (testada)"
        }

        static func previewLabel(agent: String) -> String {
            "Pré-visualizar os hooks de \(agent)"
        }

        static func installLabel(agent: String) -> String {
            "Instalar os hooks de \(agent)"
        }

        static func uninstallLabel(agent: String) -> String {
            "Remover os hooks de \(agent)"
        }

        static func installTitle(for targets: Set<AgentSource>) -> String {
            targets == AgentCatalog.installableSourceSet ? installConfirmTitle : "Instalar hooks do \(names(for: targets))?"
        }

        static func uninstallTitle(for targets: Set<AgentSource>) -> String {
            targets == AgentCatalog.installableSourceSet ? uninstallConfirmTitle : "Remover os hooks do \(names(for: targets))?"
        }

        static func installedTitle(for targets: Set<AgentSource>) -> String {
            targets == AgentCatalog.installableSourceSet ? installedTitle : "Hooks do \(names(for: targets)) instalados"
        }

        static func uninstalledTitle(for targets: Set<AgentSource>) -> String {
            targets == AgentCatalog.installableSourceSet ? uninstalledTitle : "Hooks do \(names(for: targets)) removidos"
        }

        static func backupNote(_ path: String) -> String {
            "Antes de qualquer alteração, uma cópia dos arquivos existentes é salva em:\n\(path)"
        }

        static func footer(backupPath: String) -> String {
            "\(neverAutomatic)\n\(backupNote(backupPath))"
        }

        static func installConfirmMessage(preview: String, backupPath: String) -> String {
            "\(preview)\n\n\(backupNote(backupPath))"
        }

        static func uninstallConfirmMessage(backupPath: String) -> String {
            "Somente as entradas adicionadas pelo Stark Bar serão removidas; os demais hooks permanecem.\n\n\(backupNote(backupPath))"
        }

        static func installDone(backupPath: String) -> String {
            "Hooks instalados. Backup dos arquivos anteriores em \(backupPath)."
        }

        static func uninstallDone(backupPath: String) -> String {
            "Hooks removidos. Backup dos arquivos anteriores em \(backupPath)."
        }
    }
}
