import Foundation

extension Strings {
    enum Onboarding {
        static let windowTitle = "Guia de início do Stark Bar"
        static let title = "Bem-vindo ao Stark Bar"
        static let subtitle = "Três passos rápidos e os seus assistentes de código ganham vida na Touch Bar, no HUD ou na barra de menus."
        static let finish = "Concluir"
        static let finishAccessibility = "Concluir o guia de início"
        static let reopenHint = "Você pode reabrir este guia pelo menu do Stark Bar, em Guia de início…"

        static let touchBarHeader = "1. Superfície"
        static let touchBarRowTitle = "Touch Bar deste Mac"
        static let touchBarChecking = "Verificando…"
        static let touchBarReadyBadge = "Pronta"
        static let touchBarReadyDetail = "Touch Bar detectada e integração global disponível: os hologramas aparecem com qualquer app em primeiro plano."
        static let touchBarIntegrationBadge = "Limitada"
        static let touchBarIntegrationDetail = "Touch Bar detectada, mas a integração global não está disponível neste macOS. Os hologramas só aparecem com o Stark Bar em primeiro plano."
        static let touchBarMissingBadge = "Não encontrada"
        static let touchBarMissingDetail = "Este Mac não tem Touch Bar. Sem problema: no modo Automático o Stark Bar usa o HUD flutuante; você também pode escolher a barra de menus abaixo."
        static let touchBarCheckingDetail = "Procurando a Touch Bar e a integração global…"

        static let agentsNone = "Nenhum agente ligado: ligue ao menos um para ver hologramas."
        static let agentEnableLabel = "Usar este agente"
        static let surfaceRowTitle = "Onde mostrar"
        static let surfaceAccessibility = "Superfície de apresentação"
        static let surfaceAutomaticWithTouchBar = "Automático: usa a Touch Bar deste Mac."
        static let surfaceAutomaticWithoutTouchBar = "Automático: sem Touch Bar, usa o HUD flutuante."
        static let surfaceAutomaticLimited = "Automático: a Touch Bar só aparece com o Stark Bar em primeiro plano neste macOS; o HUD flutuante é a alternativa."
        static let surfaceTouchBar = "Touch Bar: os hologramas ocupam a Touch Bar."
        static let surfaceTouchBarMissing = "Touch Bar escolhida, mas este Mac não tem uma; o Stark Bar usa o HUD flutuante."
        static let surfaceHUD = "HUD flutuante: uma janela pequena com os hologramas, sobre as outras."
        static let surfaceMenuBar = "Barra de menus: o estado dos agentes fica no ícone do Stark Bar."
        static let hooksHeader = "2. Agentes e integração"
        static let hooksFooter = "Nada é instalado sem a sua confirmação: você vê o que será alterado e uma cópia dos arquivos é salva antes. Depois de instalar, reinicie as sessões abertas dos agentes (o Codex ainda pede para confiar nos hooks com /hooks)."
        static let installedBadge = "Instalado"
        static let notInstalledBadge = "Não instalado"
        static let outdatedBadge = "Desatualizado"
        static let install = "Instalar…"
        static let reinstall = "Reinstalar…"

        static func hooksInstalled(agent: String) -> String {
            "Hooks de \(agent) instalados. Reinicie as sessões abertas desse agente para começarem a enviar eventos."
        }

        static func agentModeAccessibility(agent: String) -> String {
            "Modo de integração de \(agent)"
        }

        static func hookDetail(summary: IntegrationSummary) -> String {
            guard summary.showsTrustNotice else {
                return summary.detail
            }
            return "\(summary.detail) \(Strings.Integration.trustShort)"
        }

        static func hookDetail(installed: Bool, outdated: Bool) -> String {
            if outdated {
                return "Os hooks existem, mas estão desatualizados (porta ou encaminhador). Reinstale para corrigir."
            }
            return installed ? "Tudo configurado para este agente." : "Ainda não configurado. Instale para o holograma reagir."
        }

        static func installAccessibility(agent: String) -> String {
            "Instalar os hooks de \(agent)"
        }

        static func serverIssue(port: UInt16, reason: String) -> String {
            "O servidor local não subiu na porta \(port): \(Strings.serverFailureCause(reason)). Mude a porta em Preferências › Avançado."
        }

        static let testHeader = "3. Testar"
        static let demoTitle = "Ver os hologramas"
        static let demoDetail = "Toca uma sequência com todos os estados na Touch Bar. Não instala nem altera nada."
        static let demoDetailWithoutTouchBar = "Toca a sequência de estados na superfície escolhida. Sem Touch Bar, ela aparece no HUD flutuante ou na barra de menus."
        static let demoButton = "Testar"
        static let demoAgainButton = "Testar de novo"
        static let demoAccessibility = "Tocar a demonstração dos hologramas"
        static let demoDoneBadge = "Visto"
        static let demoPendingBadge = "Pendente"
        static let loginTitle = "Abrir ao iniciar sessão"
        static let loginOptional = "Opcional. Mantém o Stark Bar disponível sempre que você ligar o Mac."
        static let loginApproval = "Aguardando aprovação em Ajustes do Sistema › Geral › Itens de Início."
        static let loginUnavailable = "Indisponível fora de um pacote .app instalado."
        static func loginFailure(_ message: String) -> String {
            "Não foi possível alterar: \(message)"
        }

        static func progress(done: Int, total: Int) -> String {
            "\(done) de \(total) passos prontos"
        }
    }
}
