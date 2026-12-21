import AppKit

@MainActor
enum DiagnosticsStyle {
    enum Metrics {
        static let windowSize = NSSize(width: 980, height: 740)
        static let windowMinimumSize = NSSize(width: 660, height: 540)
        static let contentInset: CGFloat = 20
        static let twoColumnBreakpoint: CGFloat = 700
        static let previewSide: CGFloat = 56
        static let previewSlot: CGFloat = 64
        static let bannerPadding: CGFloat = 16
        static let rowMinimumHeight: CGFloat = 34
        static let rowLabelWidth: CGFloat = 168
        static let rowVerticalPadding: CGFloat = 8
        static let cardHeaderHeight: CGFloat = 44
        static let eventsTableHeight: CGFloat = 232
        static let eventRowHeight: CGFloat = 24
        static let timeColumnWidth: CGFloat = 84
        static let agentColumnWidth: CGFloat = 132
        static let actionBarHeight: CGFloat = 56
        static let compactActionBarHeight: CGFloat = 92
        static let filterWidth: CGFloat = 170
    }

    @MainActor
    enum Colors {
        static let hudBackground = PreferencesStyle.Colors.dynamic(
            light: NSColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1),
            dark: NSColor(srgbRed: 0.035, green: 0.055, blue: 0.09, alpha: 1)
        )

        static let hudGlow = PreferencesStyle.Colors.dynamic(
            light: NSColor(srgbRed: 0.0, green: 0.55, blue: 0.75, alpha: 1),
            dark: NSColor(srgbRed: 0.30, green: 0.82, blue: 1.0, alpha: 1)
        )

        static func tint(for status: DiagnosticsViewModel.Status) -> NSColor {
            switch status {
            case .ok:
                return PreferencesStyle.Colors.success
            case .attention:
                return PreferencesStyle.Colors.warning
            case .error:
                return PreferencesStyle.Colors.danger
            case .unknown:
                return PreferencesStyle.Colors.secondaryText
            }
        }

        static func text(for status: DiagnosticsViewModel.Status) -> NSColor {
            switch status {
            case .ok:
                return PreferencesStyle.Colors.successText
            case .attention:
                return PreferencesStyle.Colors.warningText
            case .error:
                return PreferencesStyle.Colors.dangerText
            case .unknown:
                return PreferencesStyle.Colors.secondaryText
            }
        }
    }
}

extension DiagnosticsViewModel.Status {
    var level: StatusLevel {
        switch self {
        case .ok:
            return .ok
        case .attention:
            return .attention
        case .error:
            return .error
        case .unknown:
            return .neutral
        }
    }
}

@MainActor
final class DiagnosticsBackgroundView: NSView {
    override var isOpaque: Bool {
        true
    }

    override func draw(_ dirtyRect: NSRect) {
        DiagnosticsStyle.Colors.hudBackground.setFill()
        bounds.fill()
        let glow = DiagnosticsStyle.Colors.hudGlow
        let gradient = NSGradient(colors: [glow.withAlphaComponent(0.14), glow.withAlphaComponent(0)])
        let height = min(bounds.height, 220)
        gradient?.draw(in: NSRect(x: 0, y: bounds.maxY - height, width: bounds.width, height: height), angle: -90)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
