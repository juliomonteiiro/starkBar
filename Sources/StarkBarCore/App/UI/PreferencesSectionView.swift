import AppKit

@MainActor
final class PreferencesSectionView: NSStackView {
    let card: PreferencesGroupView

    init(header: String? = nil, rows: [NSView], footer: String? = nil) {
        card = PreferencesGroupView(rows: rows)
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = PreferencesStyle.Spacing.xs
        translatesAutoresizingMaskIntoConstraints = false

        if let header {
            let label = PreferencesStyle.sectionHeader(header)
            addArrangedSubview(label)
            setCustomSpacing(PreferencesStyle.Spacing.s, after: label)
        }

        addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        if let footer {
            let label = PreferencesStyle.footerLabel(footer)
            addArrangedSubview(label)
            setCustomSpacing(PreferencesStyle.Spacing.s, after: card)
            label.widthAnchor.constraint(equalTo: widthAnchor, constant: -PreferencesStyle.Metrics.rowHorizontalPadding * 2).isActive = true
        }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

@MainActor
final class PreferencesGroupView: NSView {
    init(rows: [NSView]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        var arranged: [NSView] = []
        for (index, row) in rows.enumerated() {
            if index > 0 {
                arranged.append(PreferencesDividerView())
            }
            arranged.append(row)
        }

        let stack = NSStackView(views: arranged)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        arranged.forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = PreferencesStyle.Radius.card
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: radius, yRadius: radius)
        PreferencesStyle.Colors.cardFill.setFill()
        path.fill()
        PreferencesStyle.Colors.cardStroke.setStroke()
        path.lineWidth = 0.5
        path.stroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

@MainActor
final class PreferencesDividerView: NSView {
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 1)
    }

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ dirtyRect: NSRect) {
        PreferencesStyle.Colors.separator.setFill()
        let inset = PreferencesStyle.Metrics.rowHorizontalPadding
        NSRect(x: inset, y: 0, width: max(bounds.width - inset, 0), height: 1).fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
