import Foundation

enum CheckStatus: String, Codable, Equatable {
    case passed
    case failed
    case warning
    case unverified
}

struct DiagnosticCheck: Codable, Equatable {
    var name: String
    var status: CheckStatus
    var detail: String
}

struct CompatibilityReport: Codable, Equatable {
    var generatedAt: String
    var checks: [DiagnosticCheck]
    var publicTouchBarReady: Bool
    var globalIntegrationEstablished: Bool
    var structuralLimitationFound: Bool
    var notes: [String]

    func renderText() -> String {
        var lines: [String] = [
            "Stark Bar — Relatório de compatibilidade",
            "Gerado em: \(generatedAt)",
            ""
        ]

        for check in checks {
            lines.append("[\(check.status.rawValue.uppercased())] \(check.name): \(check.detail)")
        }

        lines.append("")
        lines.append("NSTouchBar público pronto: \(publicTouchBarReady ? "sim" : "não")")
        lines.append("Integração global estabelecida: \(globalIntegrationEstablished ? "sim" : "não")")
        lines.append("Limitação estrutural: \(structuralLimitationFound ? "sim" : "não")")

        if !notes.isEmpty {
            lines.append("")
            lines.append("Notas:")
            for note in notes {
                lines.append("- \(note)")
            }
        }

        return lines.joined(separator: "\n")
    }
}

enum CompatibilityEvaluator {
    static func evaluate(
        architecture: String,
        modelIdentifier: String,
        touchBarHardwarePresent: Bool,
        touchBarServerRunning: Bool,
        publicAPIAvailable: Bool,
        dfrFoundationLoadable: Bool,
        privateSelectorsPresent: Bool,
        globalIntegrationEstablished: Bool
    ) -> CompatibilityReport {
        var checks: [DiagnosticCheck] = []

        let intel = architecture == "x86_64"
        checks.append(
            DiagnosticCheck(
                name: "Arquitetura",
                status: intel ? .passed : .warning,
                detail: architecture
            )
        )

        let expectedModel = modelIdentifier == "MacBookPro16,1"
        checks.append(
            DiagnosticCheck(
                name: "Modelo",
                status: expectedModel ? .passed : .warning,
                detail: modelIdentifier
            )
        )

        checks.append(
            DiagnosticCheck(
                name: "Hardware Touch Bar",
                status: touchBarHardwarePresent ? .passed : .failed,
                detail: touchBarHardwarePresent ? "Touch Bar Display detectado" : "Touch Bar Display ausente"
            )
        )

        checks.append(
            DiagnosticCheck(
                name: "TouchBarServer",
                status: touchBarServerRunning ? .passed : .failed,
                detail: touchBarServerRunning ? "em execução" : "não encontrado"
            )
        )

        checks.append(
            DiagnosticCheck(
                name: "API pública NSTouchBar",
                status: publicAPIAvailable ? .passed : .failed,
                detail: publicAPIAvailable ? "disponível no SDK/runtime" : "indisponível"
            )
        )

        checks.append(
            DiagnosticCheck(
                name: "DFRFoundation",
                status: dfrFoundationLoadable ? .passed : .warning,
                detail: dfrFoundationLoadable ? "carregável via dyld" : "não carregável"
            )
        )

        checks.append(
            DiagnosticCheck(
                name: "Seletores privados AppKit",
                status: .warning,
                detail: privateSelectorsPresent
                    ? "presentes; a apresentação global fica isolada na ponte privada"
                    : "ausentes nesta versão do macOS"
            )
        )

        checks.append(
            DiagnosticCheck(
                name: "Integração global",
                status: globalIntegrationEstablished ? .passed : .unverified,
                detail: globalIntegrationEstablished
                    ? "apresentação global ativa"
                    : "inativa no momento"
            )
        )

        let publicReady = touchBarHardwarePresent && touchBarServerRunning && publicAPIAvailable
        let structuralLimitation = !touchBarHardwarePresent || !publicAPIAvailable

        var notes: [String] = [
            "A API pública NSTouchBar continua contextual e permanece como fallback.",
            "Com um agente trabalhando, a apresentação global experimental mantém o JARVIS (Claude Code) e o ULTRON (Cursor) visíveis em qualquer app.",
            "O Control Strip deve permanecer visível no modo appWithControlStrip.",
            "Os hooks dos agentes só são alterados após pré-visualização e ação explícita."
        ]

        if !intel {
            notes.append("Esta compilação não foi validada como x86_64.")
        }

        return CompatibilityReport(
            generatedAt: ISO8601DateFormatter().string(from: Date()),
            checks: checks,
            publicTouchBarReady: publicReady,
            globalIntegrationEstablished: globalIntegrationEstablished,
            structuralLimitationFound: structuralLimitation,
            notes: notes
        )
    }
}
