import Foundation

extension Strings.Presentation {
    enum Reason {
        static let chosen = "escolhida nas Preferências"
        static let automaticWithTouchBar = "automático: Touch Bar detectada"
        static let automaticWithoutTouchBar = "automático: este Mac não tem Touch Bar disponível"
        static let touchBarUnavailable = "Touch Bar escolhida, mas indisponível; usando o HUD flutuante"

        static func text(_ reason: PresentationResolution.Reason) -> String {
            switch reason {
            case .chosen:
                return chosen
            case .automaticWithTouchBar:
                return automaticWithTouchBar
            case .automaticWithoutTouchBar:
                return automaticWithoutTouchBar
            case .touchBarUnavailable:
                return touchBarUnavailable
            }
        }
    }

    enum Diagnostics {
        static let activeSurfaceLabel = "Superfície ativa"
        static let requestedSurfaceLabel = "Superfície pedida"
        static let fallbackBadge = "Alternativa"

        static func activeSurfaceValue(_ resolution: PresentationResolution) -> String {
            "\(surfaceName(resolution.active)) — \(Reason.text(resolution.reason))"
        }

        static func requestedSurfaceValue(_ resolution: PresentationResolution) -> String {
            surfaceName(resolution.requested)
        }
    }

    enum HUD {
        static let windowTitle = "Hologramas do Stark Bar"
        static let accessibilityLabel = "Hologramas dos assistentes"
        static let show = "Mostrar HUD"
        static let hide = "Ocultar HUD"
    }

    enum MenuBar {
        static let toolTip = "Stark Bar"
        static let noAgentsActive = "Nenhum assistente ativo"
        static let activeCount = "ativos"
        static let openDiagnostics = "Abrir diagnóstico"
        static let mutedSuffix = "silenciado"
        static let pausedSuffix = "pausado"
        static let disabledSuffix = "desativado"
        static let mute = "Silenciar avisos"
        static let unmute = "Reativar avisos"
        static let pause = "Pausar agente"
        static let resume = "Retomar agente"
        static let openPreferences = "Preferências do agente…"

        static func badgeAccessibility(activeCount: Int) -> String {
            activeCount == 1 ? "1 assistente ativo" : "\(activeCount) assistentes ativos"
        }

        static func agentTitle(name: String, state: String, flags: [String]) -> String {
            let suffix = flags.isEmpty ? "" : " (\(flags.joined(separator: ", ")))"
            return "\(name) — \(state)\(suffix)"
        }
    }
}
