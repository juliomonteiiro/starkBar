import Foundation

extension Strings {
    enum Advanced {
        static let serverSection = "Servidor local"
        static let port = "Porta"
        static let applyPort = "Aplicar"
        static let serverFooter = "O servidor escuta apenas em 127.0.0.1. Depois de mudar a porta, reinstale as integrações dos agentes no painel Hooks."
        static let sessionSection = "Sessões"
        static let staleWorkTimeout = "Trabalho parado após"
        static let staleWorkTimeoutDetail = "Sem eventos, o assistente volta ao repouso."
        static let inactivityTimeout = "Sessão inativa após"
        static let inactivityTimeoutDetail = "A sessão deixa de contar como ativa."
        static let loginSection = "Inicialização"
        static let openAtLogin = "Abrir ao iniciar sessão"
        static let openLoginSettings = "Ajustes do Sistema…"
        static let loggingSection = "Registro"
        static let logLevel = "Nível de log"
        static let logLevelDetail = "O que o Stark Bar escreve no log de diagnóstico. Vale na hora."
        static let transferSection = "Configurações"
        static let transferTitle = "Exportar e importar"
        static let transferDetail = "Salva ou lê um arquivo JSON só com as preferências."
        static let transferFooter = "O arquivo não leva caminhos nem dados pessoais. Ao importar, tudo é validado e limitado aos valores aceitos."
        static let exportButton = "Exportar…"
        static let importButton = "Importar…"
        static let exportPanelTitle = "Exportar configurações"
        static let exportPanelPrompt = "Exportar"
        static let importPanelTitle = "Importar configurações"
        static let importPanelPrompt = "Importar"
        static let exportFailure = "Não foi possível exportar"
        static let importFailure = "Não foi possível importar"
        static let importConfirmTitle = "Importar estas configurações?"
        static let importConfirmAction = "Importar"
        static let defaultsSection = "Padrões"
        static let restoreDefaults = "Restaurar todas as configurações"
        static let restoreDefaultsDetail = "Mantém a porta do servidor."
        static let restoreAllButton = "Restaurar tudo…"
        static let restoreConfirmTitle = "Restaurar todas as configurações?"
        static let restoreConfirmMessage = "Assistentes, aparência, tempos, toque e movimento voltam aos valores originais. A porta do servidor é mantida."
        static let restoreConfirmAction = "Restaurar tudo"
        static let loginUnavailableError = "Execute o Stark Bar a partir de um pacote .app."

        static func logLevelTitle(_ level: LogLevel) -> String {
            switch level {
            case .info:
                return "Informações"
            case .warning:
                return "Avisos"
            case .error:
                return "Erros"
            }
        }

        static func exportDone(fileName: String) -> String {
            "Configurações exportadas para \(fileName)."
        }

        static func importDone(fileName: String) -> String {
            "Configurações importadas de \(fileName)."
        }

        static func importConfirmMessage(portChange: PreferencesTransfer.PortChange?) -> String {
            let base = "As configurações atuais serão substituídas pelas do arquivo."
            guard let portChange else {
                return base
            }
            return "\(base) A porta do servidor vai de \(portChange.from) para \(portChange.to); o servidor será reiniciado e as integrações dos agentes precisarão ser reinstaladas no painel Hooks."
        }

        static var portInvalid: String {
            let limits = StarkBarPreferences.Limits.serverPort
            return "Informe uma porta entre \(limits.lowerBound) e \(limits.upperBound)."
        }

        static let portUnchanged = "Esta já é a porta em uso."
        static let portConfirmTitle = "Mudar a porta do servidor local?"
        static let portConfirmAction = "Aplicar e reiniciar servidor"
        static let loginEnabled = "O Stark Bar abrirá ao iniciar sessão."
        static let loginDisabled = "Desligado."
        static let loginRequiresApproval = "Aguardando aprovação em Ajustes do Sistema › Geral › Itens de Início."
        static let loginUnavailable = "Indisponível: execute o Stark Bar a partir de um pacote .app (por exemplo, dist/StarkBar.app)."

        static func portConfirmMessage(from current: UInt16, to next: UInt16) -> String {
            "O servidor sairá da porta \(current) e passará a escutar em 127.0.0.1:\(next). Os hooks já instalados continuam apontando para a porta anterior; reinstale-os no painel Hooks para usar a nova."
        }

        static func portApplied(_ port: UInt16, running: Bool) -> String {
            running
                ? "Ativo em 127.0.0.1:\(port). Reinstale os hooks no painel Hooks."
                : "Reiniciado em 127.0.0.1:\(port), mas ainda não respondeu. Verifique se a porta está livre."
        }

        static func portCurrent(_ port: UInt16, running: Bool) -> String {
            running ? "Ativo em 127.0.0.1:\(port)." : "Inativo em 127.0.0.1:\(port)."
        }

        static func loginFailure(_ detail: String) -> String {
            "Não foi possível alterar a abertura no login: \(detail)"
        }
    }
}
