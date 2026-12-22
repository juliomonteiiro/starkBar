import Foundation

extension Strings {
    enum Stats {
        static let kilobytesPerSecond = "KB/s"
        static let megabytesPerSecond = "MB/s"
        static let gigabytesPerSecond = "GB/s"
        static let rpmUnit = "RPM"

        static func metricName(_ metric: SystemMetric) -> String {
            switch metric {
            case .cpu:
                return "CPU"
            case .memory:
                return "Memória RAM"
            case .gpu:
                return "GPU"
            case .storage:
                return "Armazenamento"
            case .temperature:
                return "Temperatura"
            case .network:
                return "Rede"
            case .battery:
                return "Bateria"
            case .fan:
                return "Ventoinha"
            }
        }

        static func metricShortLabel(_ metric: SystemMetric) -> String {
            switch metric {
            case .cpu:
                return "CPU"
            case .memory:
                return "RAM"
            case .gpu:
                return "GPU"
            case .storage:
                return "DISCO"
            case .temperature:
                return "TEMP"
            case .network:
                return "REDE"
            case .battery:
                return "BAT"
            case .fan:
                return "FAN"
            }
        }

        static func reasonMessage(_ reason: MetricUnavailableReason) -> String {
            switch reason {
            case .sensorMissing:
                return "Este Mac não tem esse sensor ou ele não respondeu."
            case .notSupportedOnThisMac:
                return "Esta leitura não é compatível com este Mac."
            case .permissionDenied:
                return "O macOS não permitiu ler este sensor."
            case .notYetSampled:
                return "Ainda não houve leitura."
            case .disabled:
                return "Métrica desligada nas Preferências."
            }
        }
    }
}

extension Strings.Stats {
    enum Strip {
        static let menuTitle = "Estatísticas"
        static let customizationLabel = "Estatísticas do sistema"
        static let accessibilityLabel = "Estatísticas do sistema"
        static let downloadArrow = "↓"
        static let uploadArrow = "↑"
        static let chargingMark = "⚡"

        static func menuRow(name: String, value: String) -> String {
            "\(name): \(value)"
        }

        static func networkRates(download: String, upload: String) -> String {
            "\(downloadArrow) \(download)  \(uploadArrow) \(upload)"
        }

        static func accessibilityValue(name: String, value: String) -> String {
            "\(name) \(value)"
        }

        static func accessibilitySummary(_ parts: [String]) -> String {
            "\(accessibilityLabel): \(parts.joined(separator: ", "))"
        }
    }
}

extension Strings.Panes {
    static let stats = "Estatísticas"
    static let statsSubtitle = "Métricas do sistema na Touch Bar, no HUD e no menu: escolha o que aparece, o visual e os limites de alerta."
    static let statsRestoreMessage = "Métricas, ordem, estilo, intervalo, unidade de temperatura e limites de alerta voltam aos valores originais."
}

extension Strings.Stats {
    static func surfaceName(_ surface: String) -> String {
        switch surface {
        case StatsSurfaceID.touchBar:
            return "Touch Bar"
        case StatsSurfaceID.hud:
            return "HUD flutuante"
        case StatsSurfaceID.menuBar:
            return "Barra de menus"
        case StatsSurfaceID.preferencesPreview:
            return "Prévia das Preferências"
        default:
            return surface
        }
    }

    static func surfaceList(_ surfaces: [String]) -> String {
        surfaces.map(surfaceName).joined(separator: ", ")
    }

    static func intervalValue(seconds: Int) -> String {
        "\(seconds) s"
    }

    static func temperatureUnitName(_ unit: TemperatureUnit) -> String {
        unit == .celsius ? "Celsius (°C)" : "Fahrenheit (°F)"
    }

    static func styleName(_ style: StatsStyle) -> String {
        style == .aneis ? "Anéis luminosos" : "Barras segmentadas"
    }
}

extension Strings.Stats {
    enum Pane {
        static let previewSection = "Prévia ao vivo"
        static let previewCaption = "Leituras reais deste Mac. O que não tem sensor fica de fora, nunca com valor inventado."
        static let previewAccessibilityLabel = "Prévia das estatísticas do sistema"
        static let previewDisabled = "Estatísticas desligadas"
        static let previewNoMetrics = "Nenhuma métrica ligada"
        static let previewWaiting = "Aguardando a primeira leitura…"
        static let previewUnavailable = "Nenhuma métrica ligada tem leitura neste Mac"

        static let generalSection = "Geral"
        static let masterTitle = "Mostrar estatísticas do sistema"
        static let masterDetail = "Liga ou desliga as estatísticas na Touch Bar, no HUD flutuante e na barra de menus."
        static let surfacesTitle = "Onde aparecem agora"
        static let surfacesDetail = "Superfícies que estão mostrando as estatísticas neste momento."
        static let surfacesNone = "Nenhuma superfície mostra estatísticas no momento."
        static let surfacesOff = "Desligadas: nada aparece em nenhuma superfície."
        static let warningDisabled = "As estatísticas estão desligadas. Ligue a chave acima para vê-las na Touch Bar, no HUD e no menu."
        static let warningNoMetrics = "Nenhuma métrica está ligada. Marque ao menos uma na lista abaixo."

        static let metricsSection = "Métricas"
        static let metricsFooter = "A ordem da lista é a ordem na barra. Use as setas para reordenar."
        static let metricOff = "Desligada"
        static let metricWaiting = "Aguardando a primeira leitura"
        static let metricStatsOff = "Estatísticas desligadas"

        static func toggleLabel(metric: String) -> String {
            "Mostrar \(metric)"
        }

        static func moveUp(metric: String) -> String {
            "Mover \(metric) para cima"
        }

        static func moveDown(metric: String) -> String {
            "Mover \(metric) para baixo"
        }

        static func reading(_ value: String) -> String {
            "Lendo agora: \(value)"
        }

        static func unavailable(_ reason: String) -> String {
            "Indisponível: \(reason)"
        }

        static let styleSection = "Visual"
        static let styleTitle = "Estilo"
        static let styleDetail = "Anéis luminosos com a porcentagem no centro ou barras horizontais segmentadas."
        static let intervalTitle = "Atualizar a cada"
        static let intervalDetail = "Intervalos maiores gastam menos energia."
        static let temperatureTitle = "Unidade de temperatura"
        static let temperatureDetail = "Só muda a exibição. Os limites de temperatura continuam em °C."
        static let labelsTitle = "Mostrar rótulos"
        static let labelsDetail = "Nome curto ao lado de cada leitura."
        static let compactTitle = "Modo compacto automático"
        static let compactDetail = "Remove rótulos e reduz os medidores quando não couber na barra."

        static let thresholdsSection = "Limites de alerta"
        static let thresholdsFooter = "A leitura fica âmbar a partir de Atenção e vermelha a partir de Crítico. Valores fora da faixa ou invertidos são ajustados."
        static let attentionCaption = "Atenção"
        static let criticalCaption = "Crítico"
        static let percentUnit = "%"
        static let celsiusUnit = "°C"

        static func thresholdDetail(lower: Int, upper: Int) -> String {
            "Valores de \(lower) a \(upper)."
        }

        static func attentionLabel(metric: String) -> String {
            "Limite de atenção de \(metric)"
        }

        static func criticalLabel(metric: String) -> String {
            "Limite crítico de \(metric)"
        }
    }

    enum Diagnostics {
        static let card = "Estatísticas do sistema"
        static let enabledLabel = "Estatísticas"
        static let on = "Ligadas"
        static let off = "Desligadas"
        static let activeMetrics = "Métricas ativas"
        static let none = "Nenhuma"
        static let availableSensors = "Sensores disponíveis"
        static let noReadings = "Nenhum ainda"
        static let unavailableBadge = "Indisponível"
        static let interval = "Intervalo de coleta"
        static let averageCost = "Custo médio por amostra"
        static let noSamples = "Sem amostras ainda"
        static let samples = "Amostras coletadas"
        static let hub = "Coleta"
        static let hubRunning = "Em execução"
        static let hubPaused = "Pausada"
        static let hubPausedDisabled = "Pausada (estatísticas desligadas)"
        static let hubPausedNoMetrics = "Pausada (nenhuma métrica ligada)"
        static let hubPausedNoSurface = "Pausada (nenhuma superfície visível)"
        static let visibleSurfaces = "Superfícies visíveis"

        static func unavailableLabel(metric: String) -> String {
            "\(metric) (sensor)"
        }

        static func cost(milliseconds: Double) -> String {
            if milliseconds < 0.1 {
                return "menos de 0,1 ms"
            }
            let tenths = Int((milliseconds * 10).rounded())
            return "\(tenths / 10),\(tenths % 10) ms"
        }
    }
}
