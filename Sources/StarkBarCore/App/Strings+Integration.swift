import Foundation

extension Strings.IntegrationModes {
    static let stateTitle = "Estado da integração"
    static let changeConfirmAction = "Trocar modo"
    static let changedTitle = "Modo de integração alterado"
    static let changeFailureTitle = "Não foi possível trocar o modo"
    static let notifyConflictTitle = "Conflito com outro comando notify"
    static let comingSoonTitle = "Em breve"
    static let nothingToInstallTitle = "Nada a instalar"
    static let manualAlreadyTitle = "Modo manual"
    static let rolledBack = "O modo anterior foi mantido: nada ficou instalado pela metade."

    static func menuTitle(_ mode: IntegrationMode, isSupported: Bool) -> String {
        isSupported || mode != .ideExtension ? name(mode) : "\(name(mode)) (em breve)"
    }

    static func detail(for mode: IntegrationMode) -> String {
        switch mode {
        case .cliHooks:
            return "Hooks da CLI: o agente chama o encaminhador a cada evento (todos os eventos, inclusive ferramentas e subagentes)."
        case .alternativeCommand:
            return "Comando alternativo: usa o comando notify do Codex, que avisa só o fim de cada turno."
        case .ideExtension:
            return "Extensão de IDE: em breve; ainda não existe."
        case .manual:
            return "Manual: o Stark Bar não instala nada e os hooks existentes são removidos."
        }
    }

    static func confirmTitle(product: String, mode: IntegrationMode) -> String {
        "Trocar \(product) para \(name(mode))?"
    }

    static func confirmMessage(preview: String, backupPath: String) -> String {
        "\(preview)\n\nOs outros modos do Stark Bar para este agente serão removidos. \(Strings.Hooks.backupNote(backupPath))"
    }

    static func changed(product: String, mode: IntegrationMode, backupPath: String) -> String {
        "\(product) agora usa \(name(mode)). Backup dos arquivos anteriores em \(backupPath)."
    }

    static func changedManual(product: String) -> String {
        "\(product) está em modo manual: nenhuma integração do Stark Bar permanece instalada."
    }

    static func alreadyManual(product: String) -> String {
        "\(product) está em modo manual e nada do Stark Bar estava instalado. Nada foi alterado."
    }

    static func failure(_ message: String) -> String {
        "\(message)\n\(rolledBack)"
    }

    static func comingSoon(product: String, mode: IntegrationMode) -> String {
        "O modo \(name(mode)) ainda não está disponível para \(product) (em breve). Nada foi alterado."
    }

    static func unsupported(product: String, mode: IntegrationMode) -> String {
        "\(product) não oferece o modo \(name(mode)). Nada foi alterado."
    }

    static func previewManual(product: String) -> String {
        "\(product): remover todas as entradas do Stark Bar (hooks e notify) e não instalar nada."
    }

    static func previewUnsupported(product: String, mode: IntegrationMode) -> String {
        "\(product): o modo \(name(mode)) não está disponível."
    }

    static func nothingToInstall(names: String) -> String {
        "\(names) não tem modo instalável (manual ou em breve). Troque o modo no painel Assistentes."
    }

    static func otherModeInstalled(_ mode: IntegrationMode) -> String {
        "O modo \(name(mode)) ainda está instalado. Aplique o modo escolhido para trocar."
    }
}

extension Strings {
    enum Integration {
        static let installedBadge = "Instalado"
        static let notInstalledBadge = "Não instalado"
        static let outdatedBadge = "Desatualizado"
        static let conflictBadge = "Conflito"
        static let manualBadge = "Manual"
        static let comingSoonBadge = "Em breve"
        static let modeRowTitle = "Modo atual"
        static let trustRowTitle = "Confiança dos hooks"
        static let installedDetail = "Integração instalada e atualizada."
        static let notInstalledDetail = "Ainda não instalada. Instale para o holograma reagir."
        static let outdatedDetail = "A porta, os comandos ou o encaminhador não correspondem ao esperado. Reinstale para atualizar."
        static let manualDetail = "Nada é instalado por você ter escolhido o modo manual."
        static let comingSoonDetail = "Modo ainda não disponível (em breve)."
        static let manualLeftoverDetail = "Modo manual, mas ainda há entradas do Stark Bar instaladas. Remova-as no painel Hooks."
        static let trustShort = "Confie nos hooks com /hooks."
        static let trustDetail = Strings.Codex.trustHooksNotice
        static let notifyLimitation = Strings.Codex.notifyLimitation

        static func conflictDetail(program: String) -> String {
            Strings.Codex.notifyConflict(program: program)
        }

        static func versionValue(_ version: String) -> String {
            "versão \(version)"
        }

        static func menuLine(name: String, mode: IntegrationMode, badge: String) -> String {
            "\(name) · \(Strings.IntegrationModes.name(mode)) · \(badge)"
        }

        static let menuTitle = "Integrações"
    }
}
