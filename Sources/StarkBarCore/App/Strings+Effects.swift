import Foundation

extension Strings.Effects {
    static let previewSection = "Prévia da barra"
    static let previewCaption = "Simula vários agentes ao mesmo tempo com as suas opções atuais."
    static let previewAccessibilityLabel = "Prévia ao vivo da barra com vários agentes"
    static let previewAllActive = "Todos ativos"
    static let previewWaiting = "Dois ativos e uma espera"
    static let previewError = "Um com erro"
    static let previewIdle = "Todos ociosos"

    static func accessibilityLabel(base: String, units: Int?) -> String {
        guard let units else {
            return base
        }
        return "\(base), \(units) em andamento"
    }
}

extension Strings {
    enum BarSelection {
        static let summaryLabel = "Agentes na barra"
        static let shownPinned = "Visível, fixado"
        static let shownActive = "Visível, ativo"
        static let shownIdleDimmed = "Visível, ocioso esmaecido"
        static let hiddenDisabled = "Fora da barra, assistente desligado"
        static let hiddenIdle = "Fora da barra, ocioso oculto"
        static let modeAll = "modo Todos"
        static let modeLimit = "modo Limitar"
        static let criterionUrgency = "urgência"
        static let criterionFixedOrder = "ordem fixa"
        static let criterionRecent = "mais recente"
        static let compressedSlots = "slots reduzidos"
        static let normalSlots = "slots normais"

        static func shownPriority(rank: Int) -> String {
            "Visível, prioridade \(rank)"
        }

        static func hiddenOverLimit(_ limit: Int) -> String {
            "Fora da barra, limite de \(limit) atingido"
        }

        static func summary(shown: Int, total: Int, mode: String, slots: String) -> String {
            "\(shown) de \(total), \(mode), \(slots)"
        }

        static func rowLabel(name: String) -> String {
            "Barra: \(name)"
        }

        static func shownText(_ reason: LaneShownReason) -> String {
            switch reason {
            case .pinned:
                return shownPinned
            case .active:
                return shownActive
            case .priority(let rank):
                return shownPriority(rank: rank)
            case .idleDimmed:
                return shownIdleDimmed
            }
        }

        static func hiddenText(_ reason: LaneHiddenReason) -> String {
            switch reason {
            case .disabled:
                return hiddenDisabled
            case .idleHidden:
                return hiddenIdle
            case .overLimit(let limit):
                return hiddenOverLimit(limit)
            }
        }

        static func modeText(_ policy: BarSelectionPolicy) -> String {
            switch policy.mode {
            case .todos:
                return modeAll
            case .limitar:
                let criterion: String
                switch policy.criterion {
                case .urgencia:
                    criterion = criterionUrgency
                case .ordemFixa:
                    criterion = criterionFixedOrder
                case .recente:
                    criterion = criterionRecent
                }
                return "\(modeLimit) \(policy.limit), \(criterion)"
            }
        }
    }
}
