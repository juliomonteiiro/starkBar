import AppKit

@MainActor
final class DurationControl: NSStackView {
    private static let readoutWidth: CGFloat = 64

    let field: PreferenceDurationField
    var onChange: ((PreferenceDurationField, Double) -> Void)?

    private let stepper = NSStepper()
    private let readout = NSTextField(labelWithString: "")

    init(field: PreferenceDurationField) {
        self.field = field
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .centerY
        spacing = PreferencesStyle.Spacing.s - 2

        readout.alignment = .right
        readout.font = PreferencesStyle.Typography.readout
        readout.textColor = PreferencesStyle.Colors.secondaryText
        readout.widthAnchor.constraint(equalToConstant: Self.readoutWidth).isActive = true

        stepper.valueWraps = false
        stepper.increment = field.increment
        stepper.target = self
        stepper.action = #selector(stepperChanged)
        stepper.setAccessibilityLabel(field.title)

        addArrangedSubview(readout)
        addArrangedSubview(stepper)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func update(from preferences: StarkBarPreferences) {
        let range = field.range(in: preferences)
        let value = field.displayValue(in: preferences)
        stepper.minValue = range.lowerBound
        stepper.maxValue = range.upperBound
        stepper.doubleValue = value
        readout.stringValue = field.format(value)
        stepper.setAccessibilityValue(readout.stringValue)
    }

    @objc private func stepperChanged() {
        onChange?(field, stepper.doubleValue)
    }
}

@MainActor
final class SliderControl: NSStackView {
    private static let readoutWidth: CGFloat = 48

    var onChange: ((Double) -> Void)?
    let slider: NSSlider
    private let readout = NSTextField(labelWithString: "")
    private let format: (Double) -> String

    init(range: ClosedRange<Double>, accessibilityLabel: String, format: @escaping (Double) -> String) {
        self.format = format
        slider = PreferencesStyle.slider(range: range, accessibilityLabel: accessibilityLabel, target: nil, action: nil)
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .centerY
        spacing = PreferencesStyle.Spacing.s

        slider.target = self
        slider.action = #selector(sliderChanged)
        readout.alignment = .right
        readout.font = PreferencesStyle.Typography.readout
        readout.textColor = PreferencesStyle.Colors.secondaryText
        readout.widthAnchor.constraint(equalToConstant: Self.readoutWidth).isActive = true

        addArrangedSubview(slider)
        addArrangedSubview(readout)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func update(value: Double) {
        slider.doubleValue = value
        readout.stringValue = format(value)
        slider.setAccessibilityValue(readout.stringValue)
    }

    @objc private func sliderChanged() {
        update(value: slider.doubleValue)
        onChange?(slider.doubleValue)
    }
}

enum StatusLevel: Equatable {
    case ok
    case attention
    case error
    case neutral
}

@MainActor
final class StatusBadgeView: NSView {
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private(set) var level: StatusLevel = .neutral

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        iconView.imageScaling = .scaleProportionallyDown
        label.font = PreferencesStyle.Typography.caption
        label.textColor = PreferencesStyle.Colors.text

        let stack = NSStackView(views: [iconView, label])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = PreferencesStyle.Spacing.xs
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: PreferencesStyle.Spacing.xs - 1),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -(PreferencesStyle.Spacing.xs - 1)),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: PreferencesStyle.Spacing.s),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -PreferencesStyle.Spacing.s)
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var text: String {
        label.stringValue
    }

    override var intrinsicContentSize: NSSize {
        let content = subviews.first?.fittingSize ?? .zero
        return NSSize(width: content.width + 2 * PreferencesStyle.Spacing.s, height: content.height + 2 * (PreferencesStyle.Spacing.xs - 1))
    }

    func apply(level: StatusLevel, text: String) {
        self.level = level
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        iconView.image = Symbols.image(named: Self.symbols(for: level), accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        iconView.contentTintColor = Self.tint(for: level)
        label.stringValue = text
        setAccessibilityLabel(text)
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        Self.tint(for: level).withAlphaComponent(0.16).setFill()
        path.fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    private static func symbols(for level: StatusLevel) -> [String] {
        switch level {
        case .ok:
            return ["checkmark.circle.fill"]
        case .attention:
            return ["exclamationmark.triangle.fill"]
        case .error:
            return ["xmark.octagon.fill", "xmark.circle.fill"]
        case .neutral:
            return ["circle.dashed", "circle"]
        }
    }

    private static func tint(for level: StatusLevel) -> NSColor {
        switch level {
        case .ok:
            return PreferencesStyle.Colors.success
        case .attention:
            return PreferencesStyle.Colors.warning
        case .error:
            return PreferencesStyle.Colors.danger
        case .neutral:
            return PreferencesStyle.Colors.secondaryText
        }
    }
}

@MainActor
final class AgentBadgeView: NSView {
    private static let side = PreferencesStyle.Metrics.rowTileSide

    private let icon: NSImageView
    private var tint: NSColor

    init(tint: NSColor) {
        self.tint = tint
        icon = PreferencesStyle.symbol(["circle.inset.filled"], description: nil, pointSize: 14, tint: tint)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.side),
            heightAnchor.constraint(equalToConstant: Self.side),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func apply(tint: NSColor) {
        self.tint = tint
        icon.contentTintColor = tint
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        tint.withAlphaComponent(0.18).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: PreferencesStyle.Radius.tile, yRadius: PreferencesStyle.Radius.tile).fill()
    }
}

@MainActor
final class SymbolTileView: NSView {
    private let tint: NSColor
    private let side: CGFloat

    init(symbols: [String], tint: NSColor, side: CGFloat, accessibilityLabel: String? = nil) {
        self.tint = tint
        self.side = side
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let icon = PreferencesStyle.symbol(symbols, description: nil, pointSize: side * 0.55, tint: .white)
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: side),
            heightAnchor.constraint(equalToConstant: side),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(false)
        if let accessibilityLabel {
            setAccessibilityElement(true)
            setAccessibilityRole(.image)
            setAccessibilityLabel(accessibilityLabel)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ dirtyRect: NSRect) {
        tint.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: side * 0.24, yRadius: side * 0.24).fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
