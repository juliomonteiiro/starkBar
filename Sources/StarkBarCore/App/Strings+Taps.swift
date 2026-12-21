import Foundation

extension Strings {
    enum TapActions {
        static func name(_ action: TapAction) -> String {
            switch action {
            case .none:
                return "Não fazer nada"
            case .focusApp:
                return "Focar o app do agente"
            case .openProject:
                return "Abrir a pasta da sessão recente"
            case .openPreferences:
                return "Abrir as Preferências do agente"
            case .openDiagnostics:
                return "Abrir o Diagnóstico"
            case .copyStatus:
                return "Copiar resumo de status"
            case .toggleMute:
                return "Silenciar ou reativar avisos"
            case .togglePause:
                return "Pausar ou retomar o agente"
            case .openURL:
                return "Abrir um endereço"
            case .runShortcut:
                return "Rodar um atalho"
            }
        }

        static func detail(_ action: TapAction) -> String {
            switch action {
            case .none:
                return "O toque não faz nada."
            case .focusApp:
                return "Ativa o app escolhido para este agente."
            case .openProject:
                return "Abre no app a pasta da sessão mais recente; sem pasta conhecida, só foca o app."
            case .openPreferences:
                return "Abre as Preferências no painel Assistentes."
            case .openDiagnostics:
                return "Abre a janela de Diagnóstico."
            case .copyStatus:
                return "Copia uma linha com o estado atual do agente."
            case .toggleMute:
                return "Alterna os avisos deste agente."
            case .togglePause:
                return "Enquanto pausado, os eventos do agente são ignorados."
            case .openURL:
                return "Abre o endereço http ou https configurado."
            case .runShortcut:
                return "Executa um atalho do app Atalhos pelo nome."
            }
        }

        static let urlTitle = "Endereço"
        static let urlPlaceholder = "https://exemplo.com"
        static let shortcutTitle = "Nome do atalho"
        static let shortcutPlaceholder = "Nome no app Atalhos"
        static let mutedBadge = "avisos silenciados"
        static let pausedBadge = "pausado"
        static let chooseAppNeeded = "Nenhum app escolhido. Use Escolher…"
        static let invalidURLTitle = "Endereço inválido"
        static let invalidURLMessage = "Use um endereço http ou https completo."
        static let invalidShortcutTitle = "Nome de atalho inválido"
        static let invalidShortcutMessage = "Use de 1 a 80 caracteres, sem quebras de linha e sem começar com hífen."

        static func statusSummary(name: String, product: String, state: AssistantState, subagents: Int, paused: Bool, muted: Bool) -> String {
            var parts = ["\(name) (\(product)): \(AgentStates.title(state).lowercased())"]
            if subagents > 0 {
                parts.append("\(subagents) subagente\(subagents == 1 ? "" : "s")")
            }
            if paused {
                parts.append(pausedBadge)
            }
            if muted {
                parts.append(mutedBadge)
            }
            return parts.joined(separator: " · ")
        }

        static func rowTitle(agent: String) -> String {
            "Toque em \(agent)"
        }

        static func appDetail(name: String, bundleIdentifier: String, isDefault: Bool) -> String {
            let base = "\(name) · \(bundleIdentifier)"
            return isDefault ? "\(base) (padrão)" : base
        }
    }

    enum IntegrationModes {
        static let title = "Modo de integração"
        static let detail = "Como este agente envia eventos ao Stark Bar."

        static func name(_ mode: IntegrationMode) -> String {
            switch mode {
            case .cliHooks:
                return "Hooks da CLI"
            case .alternativeCommand:
                return "Comando alternativo"
            case .ideExtension:
                return "Extensão de IDE"
            case .manual:
                return "Manual (desligado)"
            }
        }
    }

    enum BarPriority {
        static let section = "Barra e prioridade"
        static let modeTitle = "Hologramas visíveis"
        static let modeDetail = "Mostrar todos os agentes ativos ou limitar a quantidade."
        static let modeAll = "Todos"
        static let modeLimit = "Limitar"
        static let limitTitle = "Máximo de hologramas"
        static let limitDetail = "Quantos agentes aparecem ao mesmo tempo (1 a 8)."
        static let criterionTitle = "Prioridade"
        static let criterionDetail = "Quem aparece primeiro quando há mais agentes que espaço."
        static let criterionUrgency = "Urgência (espera, erro, trabalho, recente)"
        static let criterionFixedOrder = "Ordem fixa dos assistentes"
        static let criterionRecent = "Mais recente"
        static let pinnedTitle = "Fixar na barra"
        static let pinnedDetail = "Agentes fixados nunca saem da barra por causa do limite."
        static let idleTitle = "Agentes ociosos"
        static let idleDetail = "O que acontece com agentes sem atividade."
        static let idleDimmed = "Esmaecidos"
        static let idleHidden = "Ocultos"
        static let footer = "O limite só vale no modo Limitar."

        static func pinnedLabel(agent: String) -> String {
            "Fixar \(agent) na barra"
        }

        static func limitValue(_ value: Int) -> String {
            "\(value)"
        }
    }

    enum Effects {
        static let section = "Efeitos"
        static let intensityTitle = "Intensidade dos efeitos"
        static let intensityDetail = "Controla o quanto ondas, estalos e urgência se destacam. Zero deixa só o essencial."
    }

    enum Presentation {
        static let section = "Onde mostrar"
        static let surfaceTitle = "Superfície"
        static let surfaceDetail = "Onde os hologramas aparecem."
        static let touchBar = "Touch Bar"
        static let floatingHUD = "HUD flutuante"
        static let menuBar = "Barra de menus"
        static let automatic = "Automático (Touch Bar, senão HUD)"
        static let hudPositionTitle = "Posição do HUD"
        static let hudSizeTitle = "Tamanho do HUD"
        static let hudFooter = "Posição e tamanho valem para o HUD flutuante."

        static func surfaceName(_ surface: PresentationSurface) -> String {
            switch surface {
            case .touchBar:
                return touchBar
            case .hudFlutuante:
                return floatingHUD
            case .barraDeMenus:
                return menuBar
            case .automatico:
                return automatic
            }
        }

        static func positionName(_ position: HUDPosition) -> String {
            switch position {
            case .topLeft:
                return "Canto superior esquerdo"
            case .topCenter:
                return "Topo, centralizado"
            case .topRight:
                return "Canto superior direito"
            case .bottomLeft:
                return "Canto inferior esquerdo"
            case .bottomCenter:
                return "Base, centralizado"
            case .bottomRight:
                return "Canto inferior direito"
            }
        }

        static func sizeName(_ size: HUDSize) -> String {
            switch size {
            case .small:
                return "Pequeno"
            case .medium:
                return "Médio"
            case .large:
                return "Grande"
            }
        }
    }
}
