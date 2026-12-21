import AppKit

@MainActor
final class PreferencesRowView: NSView {
    private let titleLabel: NSTextField
    private let detailLabel: NSTextField?
    private var trailingControl: NSView?

    init(title: String, detail: String? = nil, reservesDetail: Bool = false, leading: NSView? = nil, trailing: NSView? = nil) {
        titleLabel = PreferencesStyle.titleLabel(title)
        detailLabel = (detail ?? (reservesDetail ? "" : nil)).map { PreferencesStyle.detailLabel($0) }
        trailingControl = trailing
        super.init(frame: .zero)
        if reservesDetail, let detailLabel {
            let font = detailLabel.font ?? PreferencesStyle.Typography.rowDetail
            let lineHeight = ceil(font.ascender - font.descender + font.leading)
            detailLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: lineHeight).isActive = true
        }
        translatesAutoresizingMaskIntoConstraints = false
        build(leading: leading, trailing: trailing)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var title: String {
        titleLabel.stringValue
    }

    var detailText: String {
        detailLabel?.stringValue ?? ""
    }

    func setTitle(_ text: String) {
        titleLabel.stringValue = text
    }

    func setDetail(_ text: String, color: NSColor = PreferencesStyle.Colors.secondaryText) {
        detailLabel?.stringValue = text
        detailLabel?.textColor = color
    }

    func setEnabled(_ enabled: Bool) {
        titleLabel.textColor = enabled ? PreferencesStyle.Colors.text : PreferencesStyle.Colors.tertiaryText
        setControlsEnabled(enabled, in: trailingControl)
    }

    private func setControlsEnabled(_ enabled: Bool, in view: NSView?) {
        guard let view else {
            return
        }
        if let control = view as? NSControl {
            control.isEnabled = enabled
        }
        view.subviews.forEach { setControlsEnabled(enabled, in: $0) }
    }

    private func build(leading: NSView?, trailing: NSView?) {
        let textStack = NSStackView(views: [titleLabel] + (detailLabel.map { [$0] } ?? []))
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = PreferencesStyle.Spacing.xxs
        textStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textStack)

        let vertical = PreferencesStyle.Metrics.rowVerticalPadding
        let horizontal = PreferencesStyle.Metrics.rowHorizontalPadding
        var constraints = [
            textStack.topAnchor.constraint(equalTo: topAnchor, constant: vertical),
            textStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -vertical),
            heightAnchor.constraint(greaterThanOrEqualToConstant: PreferencesStyle.Metrics.rowMinimumHeight)
        ]

        if let leading {
            leading.translatesAutoresizingMaskIntoConstraints = false
            addSubview(leading)
            constraints += [
                leading.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontal),
                leading.centerYAnchor.constraint(equalTo: centerYAnchor),
                textStack.leadingAnchor.constraint(equalTo: leading.trailingAnchor, constant: PreferencesStyle.Spacing.m)
            ]
        } else {
            constraints.append(textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontal))
        }

        if let trailing {
            trailing.translatesAutoresizingMaskIntoConstraints = false
            addSubview(trailing)
            trailing.setContentHuggingPriority(.required, for: .horizontal)
            trailing.setContentCompressionResistancePriority(.required, for: .horizontal)
            constraints += [
                trailing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontal),
                trailing.centerYAnchor.constraint(equalTo: centerYAnchor),
                textStack.trailingAnchor.constraint(
                    lessThanOrEqualTo: trailing.leadingAnchor,
                    constant: -PreferencesStyle.Metrics.controlSpacing
                )
            ]
        } else {
            constraints.append(textStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -horizontal))
        }
        NSLayoutConstraint.activate(constraints)
    }
}
