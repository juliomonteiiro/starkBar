import Foundation

extension Strings.Diagnostics {
    static let statusOK = "OK"
    static let statusAttention = "Atenção"
    static let statusError = "Erro"
    static let statusUnknown = "Não verificado"

    static let outdated = "desatualizado"
    static let overviewTitle = "Estado geral"
    static let allGood = "Tudo funcionando"
    static let allGoodDetail = "Servidor, Touch Bar e hooks estão em ordem."
    static let probableCause = "Causa provável"
    static let suggestedAction = "Ação sugerida"
    static let problemsSection = "Problemas detectados"
    static let sessionsCard = "Sessões"
    static let simulatorCard = "Simulador de estados"
    static let simulatorDetail = "Aplica um estado de teste ao agente escolhido; some sozinho como qualquer sessão."
    static let simulatorTargetLabel = "Agente simulado"
    static let eventsCard = "Eventos recentes"
    static let eventsSection = "Eventos recentes"
    static let eventsFooter = "Só metadados: hora, agente, tipo de evento e sessão abreviada. Prompts, comandos e saídas nunca são guardados."
    static let eventsEmpty = "Nenhum evento recebido ainda. Os hooks dos agentes aparecem aqui assim que enviarem algo."
    static let eventsEmptyFiltered = "Nenhum evento deste agente ainda."
    static let eventsFilterLabel = "Filtrar eventos por agente"
    static let eventsFilterAll = "Todos os agentes"
    static let eventsTableLabel = "Eventos recentes dos hooks"
    static let eventsTimeColumn = "Hora"
    static let eventsAgentColumn = "Agente"
    static let eventsEventColumn = "Evento"
    static let invalidSession = "inválida"
    static let testSuffix = "teste"

    static let copyReport = "Copiar relatório"
    static let saveReport = "Salvar relatório…"
    static let showOnTouchBar = "Mostrar na Touch Bar"
    static let previewHooks = "Pré-visualizar hooks…"
    static let reinstallHooks = "Reinstalar hooks…"
    static let refresh = "Atualizar"
    static let reportCopied = "Relatório copiado."
    static let reportSavePanelTitle = "Salvar relatório de diagnóstico"
    static let reportSavePanelPrompt = "Salvar"
    static let reportSaveFailure = "Não foi possível salvar o relatório"
    static let contentLabel = "Painel de diagnóstico"

    static let reportFooter = "Relatório sem caminhos pessoais nem identificadores completos de sessão."

    static func reportSaved(fileName: String) -> String {
        "Relatório salvo em \(fileName)."
    }

    static func reportFileName(timestamp: String) -> String {
        "StarkBar-diagnostico-\(timestamp).txt"
    }

    static func simulateLabel(state: String) -> String {
        "Simular o estado \(state)"
    }

    static func sessionLabel(_ shortID: String) -> String {
        "sessão \(shortID)"
    }

    static func agentLabel(name: String, isTest: Bool) -> String {
        isTest ? "\(name) (\(testSuffix))" : name
    }

    static func moreIssues(_ count: Int) -> String {
        count == 1 ? "Mais 1 ponto de atenção." : "Mais \(count) pontos de atenção."
    }

    static func overviewLabel(status: String, headline: String, detail: String) -> String {
        "\(overviewTitle): \(status). \(headline). \(detail)"
    }

    static func eventsCount(_ count: Int) -> String {
        "\(eventsSection) (\(count))"
    }

    static func eventTitle(_ kind: AssistantEventKind) -> String {
        switch kind {
        case .sessionStart:
            return "Sessão iniciada"
        case .promptSubmitted:
            return "Prompt enviado"
        case .toolStarted:
            return "Ferramenta iniciada"
        case .toolFinished:
            return "Ferramenta concluída"
        case .toolFailed:
            return "Ferramenta falhou"
        case .thinkingTick:
            return "Pensando"
        case .permissionRequested:
            return "Permissão pedida"
        case .notification:
            return "Notificação"
        case .turnCompleted:
            return "Turno concluído"
        case .turnFailed:
            return "Turno com erro"
        case .turnAborted:
            return "Turno interrompido"
        case .subagentStarted:
            return "Subagente iniciado"
        case .subagentStopped:
            return "Subagente encerrado"
        case .sessionEnded:
            return "Sessão encerrada"
        }
    }

    enum Headline {
        static let serverFailed = "Servidor com falha"
        static let serverStopped = "Servidor parado"
        static let hardwareMissing = "Touch Bar não detectada"
        static let touchBarServerDown = "TouchBarServer parado"
        static let globalUnavailable = "Touch Bar global indisponível"
        static let globalOffScreen = "Touch Bar global fora da tela"
        static let publicAPIMissing = "API NSTouchBar indisponível"
        static let hooksOutdated = "Hooks desatualizados"
        static let hooksMissing = "Hooks não instalados"
        static let controlStripDown = "Control Strip parado"
        static let presentationMode = "Modo da Touch Bar fora do validado"
        static let sipDisabled = "SIP desativado"
    }

    enum Value {
        static let detected = "Detectado"
        static let notDetected = "Não detectado"
        static let running = "Em execução"
        static let stopped = "Parado"
        static let available = "Disponível"
        static let unavailable = "Indisponível"
        static let active = "Ativo"
        static let inactive = "Inativo"
        static let starting = "Iniciando"
        static let failedBadge = "Falhou"
        static let presenting = "Apresentando"
        static let standingBy = "Em espera"
        static let offScreen = "Fora da tela"
        static let notInstalled = "Não instalado"
        static let outdated = "Desatualizado"
        static let enabled = "Ativado"
        static let disabled = "Desativado"
        static let notVerified = "Não verificado"
        static let noSessions = "Nenhuma ativa"

        static let trustBadge = "Confiar via /hooks"

        static func integration(modeName: String, route: String, version: String) -> String {
            "\(modeName) · \(route) · versão testada \(version)"
        }

        static func installed(eventCount: Int) -> String {
            "Instalado · \(eventCount) eventos"
        }

        static func failed(reason: String) -> String {
            "Falhou: \(reason)"
        }

        static func otherSessions(_ count: Int) -> String {
            count == 1 ? "+ 1 sessão" : "+ \(count) sessões"
        }
    }

    enum Label {
        static let publicAPI = "API pública (NSTouchBar)"
        static let globalPresentation = "Apresentação global"

        static func integration(of agent: String) -> String {
            "Integração de \(agent)"
        }

        static func trust(of agent: String) -> String {
            "Confiança dos hooks de \(agent)"
        }

        static func configuration(of agent: String) -> String {
            "Arquivo do \(agent)"
        }
        static let sessionsRegistered = "Sessões registradas"
        static let sessionsShown = "Sessões"
    }

    enum Cause {
        static let hardwareMissing = "O macOS não lista o Touch Bar Display neste Mac."
        static let touchBarServerDown = "O processo do sistema que desenha a Touch Bar não está em execução."
        static let controlStripDown = "O processo ControlStrip do sistema não está em execução."
        static let publicAPIMissing = "O NSTouchBar não existe nesta versão do macOS."
        static let globalUnavailable = "Esta versão do macOS não expõe a API privada que o Stark Bar usa para ocupar a Touch Bar em qualquer app."
        static let globalOffScreen = "O macOS pode ter fechado a barra, por exemplo pelo X do sistema, ou outro app a trocou."
        static let serverFailed = "A porta provavelmente está ocupada por outro programa, ou o macOS recusou a conexão."
        static let serverStopped = "O servidor local não está escutando, então os hooks não chegam ao Stark Bar."
        static let hooksOutdated = "A porta, os comandos ou o encaminhador instalados não correspondem ao esperado."
        static let hooksMissing = "Sem os hooks o Stark Bar não recebe eventos do agente."
        static let presentationMode = "O Control Strip só foi validado no modo appWithControlStrip."
        static let sipDisabled = "O Stark Bar não precisa do SIP desativado, e ele protege o sistema."
    }

    enum Action {
        static let hardwareMissing = "Confira se este Mac tem Touch Bar física; sem ela o Stark Bar não tem onde aparecer."
        static let touchBarServerDown = "Reinicie o Mac para o macOS recriar o processo."
        static let controlStripDown = "Reinicie o Mac se o Control Strip não aparecer à direita."
        static let publicAPIMissing = "Atualize o macOS para uma versão com Touch Bar."
        static let globalUnavailable = "A Touch Bar pública segue como alternativa, só com o Stark Bar em primeiro plano. Procure uma versão mais nova do Stark Bar."
        static let globalOffScreen = "Use Mostrar na Touch Bar para reapresentar."
        static let serverFailed = "Troque a porta em Preferências › Avançado e reinstale as integrações dos agentes."
        static let serverStopped = "Reabra o Stark Bar ou aplique a porta de novo em Preferências › Avançado."
        static let hooksReinstall = "Use Reinstalar hooks para atualizar; você vê as mudanças antes de aceitar."
        static let hooksInstall = "Use Reinstalar hooks para instalar; você vê as mudanças antes de aceitar."
        static let presentationMode = "Em Ajustes do Sistema › Teclado › Touch Bar, escolha os controles do app com Control Strip."
        static let sipDisabled = "Reative o SIP pelo Modo de Recuperação."
    }
}
