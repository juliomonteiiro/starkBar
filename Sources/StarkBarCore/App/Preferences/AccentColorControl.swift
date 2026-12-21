import AppKit

struct AccentPreset: Equatable {
    var name: String
    var color: AccentColor

    @MainActor
    static let all: [AccentPreset] = [
        AccentPreset(name: Strings.Accent.gold, color: AccentColor(red: 0xF2, green: 0xB1, blue: 0x2E)),
        AccentPreset(name: Strings.Accent.cyan, color: AccentColor(red: 0x2F, green: 0xB8, blue: 0xF0)),
        AccentPreset(name: Strings.Accent.green, color: AccentColor(red: 0x34, green: 0xC7, blue: 0x7B)),
        AccentPreset(name: Strings.Accent.violet, color: AccentColor(red: 0x9B, green: 0x7B, blue: 0xF5)),
        AccentPreset(name: Strings.Accent.pink, color: AccentColor(red: 0xF0, green: 0x6A, blue: 0xA8))
    ]
}

@MainActor
final class AccentColorControl: NSStackView {
    var onChange: ((AccentColor?) -> Void)?

    private let agentName: String
    private var swatches: [SwatchButton] = []
    private let colorWell = NSColorWell()
    private let defaultButton: NSButton

    init(agentName: String) {
        self.agentName = agentName
        defaultButton = NSButton(title: Strings.Accent.defaultTitle, target: nil, action: nil)
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .centerY
        spacing = PreferencesStyle.Spacing.s - 2

        for preset in AccentPreset.all {
            let swatch = SwatchButton(preset: preset, agentName: agentName)
            swatch.target = self
            swatch.action = #selector(presetPicked(_:))
            swatches.append(swatch)
            addArrangedSubview(swatch)
        }

        colorWell.colorWellStyle = .minimal
        colorWell.translatesAutoresizingMaskIntoConstraints = false
        colorWell.widthAnchor.constraint(equalToConstant: 30).isActive = true
        colorWell.heightAnchor.constraint(equalToConstant: 22).isActive = true
        colorWell.target = self
        colorWell.action = #selector(wellChanged)
        colorWell.setAccessibilityLabel(Strings.Accent.customLabel(agent: agentName))
        addArrangedSubview(colorWell)

        defaultButton.target = self
        defaultButton.action = #selector(resetToDefault)
        defaultButton.bezelStyle = .rounded
        defaultButton.controlSize = .small
        defaultButton.setAccessibilityLabel(Strings.Accent.defaultLabel(agent: agentName))
        addArrangedSubview(defaultButton)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func update(accent: AccentColor?, defaultColor: NSColor) {
        for swatch in swatches {
            swatch.isChosen = accent == swatch.preset.color
        }
        colorWell.color = accent.map(PreviewAgentCell.color(for:)) ?? defaultColor
        defaultButton.isEnabled = accent != nil
    }

    @objc private func presetPicked(_ sender: SwatchButton) {
        onChange?(sender.preset.color)
    }

    @objc private func wellChanged() {
        guard let color = colorWell.color.usingColorSpace(.sRGB) else {
            return
        }
        onChange?(AccentColor(
            redComponent: Double(color.redComponent),
            greenComponent: Double(color.greenComponent),
            blueComponent: Double(color.blueComponent)
        ))
    }

    @objc private func resetToDefault() {
        onChange?(nil)
    }
}

@MainActor
final class SwatchButton: NSButton {
    private static let side: CGFloat = 20

    let preset: AccentPreset
    var isChosen = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(isChosen ? 1 : 0)
        }
    }

    init(preset: AccentPreset, agentName: String) {
        self.preset = preset
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        title = ""
        isBordered = false
        setButtonType(.momentaryChange)
        focusRingType = .exterior
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(Strings.Accent.swatchLabel(color: preset.name, agent: agentName))
        setAccessibilityValue(0)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: Self.side).isActive = true
        heightAnchor.constraint(equalToConstant: Self.side).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ dirtyRect: NSRect) {
        let fill = PreviewAgentCell.color(for: preset.color)
        fill.setFill()
        NSBezierPath(ovalIn: bounds.insetBy(dx: 3, dy: 3)).fill()
        if isChosen {
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 2
            PreferencesStyle.Colors.text.setStroke()
            ring.stroke()
        }
    }

    override func drawFocusRingMask() {
        NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill()
    }

    override var focusRingMaskBounds: NSRect {
        bounds
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
