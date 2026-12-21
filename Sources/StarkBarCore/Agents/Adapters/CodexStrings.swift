import Foundation

extension Strings {
    enum Codex {
        static let trustHooksNotice = "Para a FRIDAY reagir, abra o Codex e confie nos hooks do Stark Bar com /hooks: o Codex só executa hooks revisados e aprovados, e pede nova aprovação sempre que eles mudam (por exemplo, ao trocar a porta). O Stark Bar nunca usa --dangerously-bypass-hook-trust."
        static let notifyLimitation = "O modo notify avisa só o fim de cada turno do Codex; não mostra ferramentas, permissões nem subagentes."

        static func notifyConflict(program: String) -> String {
            "O Codex já tem um comando notify de terceiros (\(program)) em config.toml. O Stark Bar não o sobrescreve: remova-o ou use o modo hooks."
        }

        static func configurationUnreadable(path: String) -> String {
            "Não foi possível ler ou interpretar \(path). Nada foi alterado."
        }

        static func unsupportedMode(_ mode: String) -> String {
            "O Codex não oferece o modo de integração \(mode). Nada foi alterado."
        }

        static let forwarderMissing = "O encaminhador de eventos não foi encontrado no pacote do aplicativo."
    }
}
