import Foundation

enum Strings {
    static let appName = "Stark Bar"
    static let windowTitle = "Preferências do Stark Bar"
    static let cancel = "Cancelar"
    static let secondsUnit = "s"
    static let minutesUnit = "min"

    static func serverFailureCause(_ reason: String) -> String {
        let lowered = reason.lowercased()
        if lowered.contains("already in use") || lowered.contains("eaddrinuse") || lowered.contains("rawvalue: 48") {
            return "a porta já está em uso por outro programa"
        }
        return reason
    }

    static func seconds(_ value: TimeInterval, locale: Locale = .current) -> String {
        "\(number(value, locale: locale)) \(secondsUnit)"
    }

    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    static func number(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    enum Archive {
        static let notAnArchive = "Este arquivo não é uma exportação de configurações do Stark Bar."
        static let missingSchemaVersion = "O arquivo não informa a versão do formato e não pode ser importado."
        static let malformed = "O arquivo de configurações está incompleto ou danificado."

        static func tooLarge(byteCount: Int, limit: Int) -> String {
            "O arquivo tem \(byteCount / 1024) KB e passa do limite de \(limit / 1024) KB para configurações."
        }

        static func futureSchema(found: Int, supported: Int) -> String {
            "Este arquivo usa o formato \(found), mais novo que o suportado por esta versão (\(supported)). Atualize o Stark Bar para importá-lo."
        }
    }

    enum Agents {
        static let unavailable = "Indisponível"
        static let notApplicable = "—"
        static let unavailableDetail = "Em breve: adaptador ainda não implementado."

        static func comingSoon(names: String) -> String {
            "Em breve: \(names)."
        }

        static func installerNotSupportedYet(product: String) -> String {
            "O instalador de hooks do \(product) ainda não está disponível. Nada foi alterado."
        }

        static func previewUnavailable(product: String) -> String {
            "\(product): adaptador ainda não implementado; instalação indisponível."
        }

        static func adapterNotImplemented(product: String) -> String {
            "Adaptador do \(product) ainda não implementado; evento descartado."
        }
    }

    enum AgentStates {
        static func title(_ state: AssistantState) -> String {
            switch state {
            case .idle:
                return "Ocioso"
            case .thinking:
                return "Pensando"
            case .working:
                return "Trabalhando"
            case .waiting:
                return "Esperando você"
            case .completed:
                return "Concluído"
            case .error:
                return "Erro"
            case .inactive:
                return "Inativo"
            }
        }
    }

    enum TouchBar {
        static func hologramLabel(name: String, state: AssistantState) -> String {
            "\(name): \(AgentStates.title(state))"
        }
    }

    enum Menu {
        static let preferences = "Preferências…"
        static let gettingStarted = "Guia de início…"
        static let installHooks = "Instalar hooks…"
        static let reinstallHooks = "Reinstalar hooks…"
        static let changePort = "Mudar porta…"
        static let hooksMissing = "Hooks não instalados"
        static let hooksOutdated = "Hooks desatualizados"
        static let hooksMissingToolTip = "hooks não instalados"
        static let hooksOutdatedToolTip = "hooks desatualizados"
        static let showOnTouchBar = "Mostrar na Touch Bar"
        static let openDiagnostics = "Abrir diagnóstico"
        static let quit = "Encerrar Stark Bar"
        static let statusItemToolTip = "Stark Bar"
        static let statusSeparator = " · "
        static let demo = "Demonstrar assistentes"

        static func serverFailed(port: UInt16, reason: String) -> String {
            "Servidor local indisponível na porta \(port): \(Strings.serverFailureCause(reason))"
        }

        static func serverFailedToolTip(port: UInt16) -> String {
            "servidor local indisponível na porta \(port)"
        }

        static func statusLine(_ lanes: [(name: String, state: AssistantState)]) -> String {
            lanes.map { "\($0.name): \(AgentStates.title($0.state))" }.joined(separator: statusSeparator)
        }

        static func toolTip(status: String) -> String {
            "\(statusItemToolTip) — \(status)"
        }
    }

    enum Alerts {
        static let ok = "OK"
        static let noVisibleAgentsTitle = "Nenhum assistente visível"
        static func noVisibleAgentsMessage(names: AgentNames = .standard) -> String {
            "O Stark Bar só ocupa a Touch Bar enquanto \(names.joined(separator: " ou ")) estão trabalhando ou esperando por você. A Touch Bar nativa continua ativa."
        }
        static let unavailableTitle = "Touch Bar global indisponível"
        static let unavailableMessage = "Esta versão do macOS não oferece a integração que o Stark Bar usa para ocupar a Touch Bar. Abra o diagnóstico para ver os detalhes."

        static func forcePresent(_ result: ForcePresentResult, names: AgentNames = .standard) -> (title: String, message: String)? {
            switch result {
            case .noVisibleAgents:
                return (noVisibleAgentsTitle, noVisibleAgentsMessage(names: names))
            case .unavailable:
                return (unavailableTitle, unavailableMessage)
            case .presented, .failed:
                return nil
            }
        }
    }

    enum Availability {
        static let noHardware = "Touch Bar física não detectada."
        static let serverNotRunning = "Hardware presente, mas TouchBarServer não está em execução."
        static let publicAPIUnavailable = "API pública NSTouchBar indisponível."
        static let publicVisible = "NSTouchBar público visível neste aplicativo."
        static let waitingForVisibility = "Aplicativo ativo; aguardando visibilidade do NSTouchBar."
        static let foregroundOnly = "Touch Bar disponível. O conteúdo público só aparece com o app em primeiro plano."
        static let controlStripNotRunning = "ControlStrip não está em execução; o Control Strip pode não aparecer à direita."

        static func presentationModeNote(_ mode: String) -> String {
            "Modo de apresentação do sistema: \(mode). A preservação do Control Strip só foi validada em appWithControlStrip."
        }
    }

    enum Diagnostics {
        static let windowTitle = "Diagnóstico do Stark Bar"
        static let noActiveSession = "Nenhuma sessão ativa. Touch Bar nativa preservada."
        static let bothTargets = "Todos"
        static let yes = "sim"
        static let no = "não"
        static let present = "presente"
        static let absent = "ausente"
        static let active = "ativo"
        static let inactive = "inativo"
        static let starting = "iniciando"
        static let notVerified = "não verificado"
        static let none = "nenhum"
        static let sipEnabled = "ativado"
        static let sipDisabled = "desativado"
        static let environmentSection = "Ambiente"
        static let touchBarSection = "Touch Bar"
        static let serverSection = "Servidor local"
        static let hooksSection = "Hooks"
        static let architecture = "Arquitetura"
        static let model = "Modelo"
        static let processor = "Processador"
        static let memory = "Memória"
        static let macOS = "macOS"
        static let sip = "SIP"
        static let hardware = "Hardware"
        static let touchBarServer = "TouchBarServer"
        static let controlStrip = "ControlStrip"
        static let appActive = "App ativo"
        static let touchBarVisible = "NSTouchBar visível"
        static let presentationMode = "Modo de apresentação"
        static let summary = "Resumo"
        static let foregroundApp = "App em primeiro plano"
        static let globalPresenting = "Integração global apresentando"
        static let port = "Porta"
        static let state = "Estado"
        static let lastEvent = "Último evento"
        static let sessions = "Sessões registradas"
        static let claudeCode = "Claude Code"
        static let cursor = "Cursor"
        static let installed = "instalado"
        static let notInstalled = "não instalado"
        static let outdatedInstall = "Atenção: instalação desatualizada (porta ou encaminhador); reinstale os hooks"
        static let installNote = "A instalação não ocorre em silêncio. Use os botões ou --preview-hooks / --install-hooks."

        static func line(_ label: String, _ value: String) -> String {
            "\(label): \(value)"
        }

        static func failed(_ reason: String) -> String {
            "falhou (\(reason))"
        }

        static func yesNo(_ value: Bool) -> String {
            value ? yes : no
        }

        static func activeInactive(_ value: Bool) -> String {
            value ? active : inactive
        }

        static func presentAbsent(_ value: Bool) -> String {
            value ? present : absent
        }

        static func installedState(_ value: Bool) -> String {
            value ? installed : notInstalled
        }
    }

    enum Panes {
        static let assistants = "Assistentes"
        static let assistantsSubtitle = "Escolha quais assistentes aparecem na Touch Bar e como cada um se apresenta."
        static let appearance = "Aparência"
        static let appearanceSubtitle = "Brilho, tamanho e ordem dos hologramas, com prévia ao vivo."
        static let behavior = "Comportamento"
        static let behaviorSubtitle = "Quanto tempo os sinais ficam visíveis, quando a espera esquenta e como a Touch Bar se recupera."
        static let touch = "Toque"
        static let touchSubtitle = "O que acontece quando você toca num holograma da Touch Bar."
        static let hooks = "Hooks"
        static let hooksSubtitle = "Conecte os agentes de código ao Stark Bar. Nada muda sem a sua confirmação."
        static let advanced = "Avançado"
        static let advancedSubtitle = "Servidor local, sessões, abertura no login, exportação e restauração."

        static let restoreButton = "Restaurar esta seção…"
        static let restoreConfirmAction = "Restaurar"
        static let restoreConfirmTitle = "Restaurar esta seção?"
        static let sidebarAccessibilityLabel = "Painéis de Preferências"
        static let detailAccessibilityLabel = "Ajustes do painel"

        static func restoreAccessibilityLabel(for pane: PreferencesPane) -> String {
            "Restaurar a seção \(pane.title) aos valores padrão"
        }

        static func restoreConfirmMessage(for pane: PreferencesPane) -> String {
            switch pane {
            case .assistants:
                return "Assistentes ligados, nomes, cores e avisos voltam aos valores originais."
            case .appearance:
                return "Brilho, tamanho e ordem dos assistentes voltam aos valores originais."
            case .behavior:
                return "Tempos de feedback, limiares de espera, movimento reduzido e as opções da Touch Bar voltam aos valores originais."
            case .touch:
                return "A ação ao tocar, o app a focar e a abertura quando fechado voltam aos valores originais."
            case .stats:
                return statsRestoreMessage
            case .hooks:
                return ""
            case .advanced:
                return "Tempos de sessão e nível de log voltam aos valores originais, e a porta do servidor volta para \(StarkBarPreferences.Defaults.serverPort). Se a porta mudar, reinstale as integrações no painel Hooks."
            }
        }
    }

    enum Preview {
        static let caption = "Prévia ao vivo"
        static let pickerLabel = "Estado da prévia"
        static let thinking = "Pensando"
        static let working = "Trabalhando"
        static let waiting = "Espera"
        static let completed = "Concluído"
        static let error = "Erro"
        static let disabled = "Desligado"

        static func hologramLabel(name: String, state: String) -> String {
            "Prévia de \(name): \(state)"
        }
    }

    enum Accent {
        static let gold = "Dourado"
        static let cyan = "Ciano"
        static let green = "Verde"
        static let violet = "Violeta"
        static let pink = "Rosa"
        static let defaultTitle = "Padrão"

        static func swatchLabel(color: String, agent: String) -> String {
            "\(color) para \(agent)"
        }

        static func customLabel(agent: String) -> String {
            "Outra cor para \(agent)"
        }

        static func defaultLabel(agent: String) -> String {
            "Usar a cor padrão de \(agent)"
        }
    }

    enum Assistants {
        static let allHidden = "Nenhum assistente ligado: a Touch Bar nativa permanece sempre visível."
        static let enableTitle = "Exibir na Touch Bar"
        static let nameTitle = "Nome exibido"
        static let nameDetail = "Deixe em branco para usar o nome padrão."
        static let accentTitle = "Cor de destaque"
        static let accentDetail = "Muda o tom de pensando e trabalhando; espera, concluído e erro mantêm as cores de sempre."
        static let glitchTitle = "Estalo de falha"
        static let glitchDetail = "Um estalo rápido no holograma quando uma ferramenta falha."
        static let urgencyTitle = "Urgência na espera"
        static let urgencyDetail = "Ondas mais rápidas e mais brilho quanto mais tempo ele espera por você."
        static let satellitesTitle = "Satélites de subagentes"
        static let satellitesDetail = "Um ponto em órbita para cada subagente em andamento."

        static func sectionTitle(agent: String, source: String) -> String {
            "\(agent) · \(source)"
        }

        static func enableLabel(agent: String) -> String {
            "Exibir \(agent) na Touch Bar"
        }

        static func nameLabel(agent: String) -> String {
            "Nome exibido de \(agent)"
        }

        static func warningLabel(_ title: String, agent: String) -> String {
            "\(title) de \(agent)"
        }
    }

    enum Appearance {
        static let lookSection = "Hologramas"
        static let glowTitle = "Brilho"
        static let glowDetail = "Intensidade do brilho em volta dos traços."
        static let sizeTitle = "Tamanho"
        static let sizeDetail = "Escala dos hologramas dentro da Touch Bar."
        static let orderSection = "Ordem na Touch Bar"
        static let orderFooter = "Os hologramas aparecem da esquerda para a direita nesta ordem."

        static func orderDetail(position: Int, source: String) -> String {
            "\(position)º · \(source)"
        }

        static func moveUp(agent: String) -> String {
            "Mover \(agent) para cima"
        }

        static func moveDown(agent: String) -> String {
            "Mover \(agent) para baixo"
        }
    }

    enum Behavior {
        static let feedbackSection = "Sinal de fim de turno"
        static let completedFeedback = "Concluído"
        static let completedFeedbackDetail = "Quanto tempo o sinal de conclusão fica visível."
        static let errorFeedback = "Erro"
        static let errorFeedbackDetail = "Quanto tempo o sinal de erro fica visível."
        static let waitSection = "Espera por você"
        static let attentionAfter = "Atenção a partir de"
        static let attentionAfterDetail = "Ondas mais rápidas e mais brilho."
        static let urgentAfter = "Urgente a partir de"
        static let urgentAfterDetail = "Intensidade máxima da espera."
        static var waitFooter: String {
            "O nível urgente precisa ser maior que o de atenção, com pelo menos \(Strings.seconds(StarkBarPreferences.Limits.minimumUrgencyGapSeconds)) de diferença."
        }
        static let motionSection = "Movimento"
        static let reducedMotion = "Reduzir movimento"
        static let reducedMotionDetail = "Também vale quando o ajuste de Acessibilidade do sistema está desligado."
        static let touchBarSection = "Touch Bar"
        static let recoveryEnabled = "Recuperar a barra sozinho"
        static let recoveryEnabledDetail = "Reapresenta a barra quando o sistema a fecha, por exemplo pelo X."
        static let recoveryInterval = "Intervalo de recuperação"
        static let recoveryIntervalDetail = "De quanto em quanto tempo a barra é reapresentada."
        static let showsIdle = "Mostrar assistentes ociosos"
        static let showsIdleDetail = "Mantém os hologramas na barra mesmo sem trabalho em andamento."
        static let touchBarFooter = "O intervalo só vale com a recuperação ligada."
    }

    enum Touch {
        static let section = "Ao tocar num holograma"
        static let actionTitle = "Ação"
        static let actionDetail = "O que o toque faz."
        static let appTitle = "App a focar"
        static let appNotFound = "App não encontrado"
        static let chooseButton = "Escolher…"
        static let useDefaultButton = "Usar padrão"
        static let launchTitle = "Abrir se estiver fechado"
        static let launchDetail = "Abre o app quando ele não está em execução."
        static let footer = "A ação vale para toques nos hologramas da Touch Bar."
        static let chooseAppPanelTitle = "Escolher o app a focar"
        static let chooseAppPanelPrompt = "Escolher"
        static let invalidAppTitle = "Não foi possível usar este app"
        static let invalidAppMessage = "Escolha um pacote .app que tenha um identificador de pacote válido."

        static func appDetail(name: String, bundleIdentifier: String, isDefault: Bool) -> String {
            let base = "\(name) · \(bundleIdentifier)"
            return isDefault ? "\(base) (padrão)" : base
        }
    }
}
