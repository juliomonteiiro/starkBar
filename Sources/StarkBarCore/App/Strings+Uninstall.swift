import Foundation

extension Strings {
    enum Uninstall {
        static let menuItem = "Desinstalar Stark Bar…"
        static let section = "Desinstalar"
        static let rowTitle = "Desinstalar o Stark Bar"
        static let rowDetail = "Remove os hooks dos agentes, o item de login e, se quiser, as preferências."
        static let button = "Desinstalar…"
        static let confirmTitle = "Desinstalar o Stark Bar?"
        static let confirmAction = "Desinstalar"
        static let keepPreferences = "Manter minhas preferências"
        static let finderNote = "O app em si não é apagado: depois, arraste StarkBar.app da pasta Aplicativos para o Lixo."
        static let doneTitle = "Stark Bar desinstalado"
        static let doneWarningsTitle = "Stark Bar desinstalado, com avisos"
        static let failureTitle = "Não foi possível desinstalar"
        static let showInFinder = "Mostrar no Finder"
        static let quit = "Encerrar"
        static let farewell = "Até logo! O Stark Bar vai se encerrar agora."
        static let keptPreferencesLine = "Suas preferências foram mantidas."
        static let erasedPreferencesLine = "Suas preferências foram apagadas."
        static let loginItemLine = "O item de login foi removido."
        static let logsLine = "Os logs foram apagados."

        static func confirmMessage(products: [String], backupPath: String) -> String {
            let agents = products.joined(separator: ", ")
            return """
            Isto vai remover:
            • os hooks do Stark Bar de \(agents) (inclui a chave notify do Codex, se for do Stark Bar). Hooks de outros programas ficam como estão;
            • o item “Abrir ao iniciar sessão”, se estiver ligado;
            • as preferências do Stark Bar (desmarque abaixo para mantê-las) e os logs, se houver.

            Antes de alterar cada arquivo, é feito um backup em \(backupPath). \(finderNote)
            """
        }

        static func hookFailure(product: String, reason: String) -> String {
            "\(product): \(reason)"
        }

        static func loginItemWarning(reason: String) -> String {
            "Não foi possível remover o item de login: \(reason) Remova-o em Ajustes do Sistema > Geral > Itens de Início."
        }

        static func logsWarning(reason: String) -> String {
            "Não foi possível apagar os logs: \(reason)"
        }

        static func failureMessage(_ failures: [String]) -> String {
            "O item de login, as preferências e os logs ficaram como estavam, e o Stark Bar continua aberto. Corrija e tente de novo:\n" + failures.joined(separator: "\n")
        }

        static func doneMessage(_ outcome: UninstallOutcome, backupPath: String) -> String {
            var lines = [
                "Hooks removidos: " + outcome.removedAgents.map { AgentCatalog.productName(for: $0) }.joined(separator: ", ") + "."
            ]
            if outcome.loginItemRemoved {
                lines.append(loginItemLine)
            }
            if outcome.logsRemoved {
                lines.append(logsLine)
            }
            lines.append(outcome.preferencesErased ? erasedPreferencesLine : keptPreferencesLine)
            lines.append("Os backups dos hooks ficam em \(backupPath).")
            lines.append(contentsOf: outcome.warnings)
            lines.append(finderNote)
            lines.append(farewell)
            return lines.joined(separator: "\n")
        }
    }
}
