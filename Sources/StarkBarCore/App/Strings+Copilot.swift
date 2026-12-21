import Foundation

extension Strings {
    enum Copilot {
        static let product = "Copilot CLI"

        static func previewBlock(
            configurationPath: String,
            scriptPath: String,
            events: [String],
            mode: IntegrationMode,
            isInstalled: Bool
        ) -> String {
            let installed = isInstalled ? "sim" : "não"
            let delivery = mode == .alternativeCommand
                ? "- adicionar o comando alternativo configurado (ele deve imprimir somente JSON no stdout)"
                : "- adicionar command hooks que só encaminham metadados e imprimem somente JSON no stdout"
            var lines = [
                "\(product): \(configurationPath)",
                delivery,
                "- eventos (\(events.count)): \(events.joined(separator: ", "))"
            ]
            if mode == .cliHooks {
                lines.append("- script: \(scriptPath)")
            }
            lines.append("- arquivo próprio do Stark Bar; hooks de outros arquivos ficam intactos")
            lines.append("- instalado: \(installed)")
            return lines.joined(separator: "\n")
        }
    }
}
