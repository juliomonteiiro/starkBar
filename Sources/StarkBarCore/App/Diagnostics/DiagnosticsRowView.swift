import AppKit

@MainActor
final class DiagnosticsRowView: NSView {
    private let labelField = PreferencesStyle.titleLabel("")
    private let valueField = NSTextField(wrappingLabelWithString: "")
    private let badge = StatusBadgeView()
    private let problemField = NSTextField(wrappingLabelWithString: "")
    private(set) var row: DiagnosticsViewModel.Row?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        labelField.setContentHuggingPriority(.required, for: .horizontal)
        labelField.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        labelField.widthAnchor.constraint(equalToConstant: DiagnosticsStyle.Metrics.rowLabelWidth).isActive = true

        valueField.font = PreferencesStyle.Typography.rowTitle
        valueField.textColor = PreferencesStyle.Colors.secondaryText
        valueField.alignment = .right
        valueField.isSelectable = true
        valueField.lineBreakMode = .byWordWrapping
        valueField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        valueField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        badge.setContentHuggingPriority(.required, for: .horizontal)
        badge.setContentCompressionResistancePriority(.required, for: .horizontal)
        badge.setAccessibilityElement(false)

        problemField.font = PreferencesStyle.Typography.rowDetail
        problemField.isSelectable = true
        problemField.lineBreakMode = .byWordWrapping
        problemField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let top = NSStackView(views: [labelField, valueField, badge])
        top.orientation = .horizontal
        top.alignment = .centerY
        top.distribution = .fill
        top.spacing = PreferencesStyle.Metrics.controlSpacing

        let stack = NSStackView(views: [top, problemField])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = PreferencesStyle.Spacing.xs
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        top.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        problemField.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        let horizontal = PreferencesStyle.Metrics.rowHorizontalPadding
        let vertical = DiagnosticsStyle.Metrics.rowVerticalPadding
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: vertical),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -vertical),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontal),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontal),
            heightAnchor.constraint(greaterThanOrEqualToConstant: DiagnosticsStyle.Metrics.rowMinimumHeight)
        ])

        [labelField, valueField, problemField].forEach { $0.setAccessibilityElement(false) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var valueText: String {
        valueField.stringValue
    }

    var badgeView: StatusBadgeView {
        badge
    }

    var problemText: String {
        problemField.stringValue
    }

    var isProblemVisible: Bool {
        !problemField.isHidden
    }

    func apply(_ row: DiagnosticsViewModel.Row) {
        guard row != self.row else {
            return
        }
        self.row = row
        assignIfChanged(labelField, row.label)
        assignIfChanged(valueField, row.value)

        if let status = row.status, let text = row.badgeText {
            badge.isHidden = false
            badge.apply(level: status.level, text: text)
        } else {
            badge.isHidden = true
        }

        if row.cause != nil || row.action != nil {
            problemField.isHidden = false
            problemField.attributedStringValue = Self.problemText(for: row)
        } else {
            problemField.isHidden = true
            problemField.stringValue = ""
        }
        setAccessibilityLabel(Self.accessibilityLabel(for: row))
    }

    private func assignIfChanged(_ field: NSTextField, _ text: String) {
        if field.stringValue != text {
            field.stringValue = text
        }
    }

    private static func problemText(for row: DiagnosticsViewModel.Row) -> NSAttributedString {
        let status = row.status ?? .attention
        let lead = DiagnosticsStyle.Colors.text(for: status)
        let result = NSMutableAttributedString()
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.paragraphSpacing = PreferencesStyle.Spacing.xxs
        let body: [NSAttributedString.Key: Any] = [
            .font: PreferencesStyle.Typography.rowDetail,
            .foregroundColor: PreferencesStyle.Colors.secondaryText,
            .paragraphStyle: paragraph
        ]
        let emphasis: [NSAttributedString.Key: Any] = [
            .font: PreferencesStyle.Typography.caption,
            .foregroundColor: lead,
            .paragraphStyle: paragraph
        ]
        let parts = [
            row.cause.map { (Strings.Diagnostics.probableCause, $0) },
            row.action.map { (Strings.Diagnostics.suggestedAction, $0) }
        ].compactMap { $0 }
        for (index, part) in parts.enumerated() {
            result.append(NSAttributedString(string: part.0 + ": ", attributes: emphasis))
            result.append(NSAttributedString(string: part.1 + (index < parts.count - 1 ? "\n" : ""), attributes: body))
        }
        return result
    }

    static func accessibilityLabel(for row: DiagnosticsViewModel.Row) -> String {
        var parts = ["\(row.label): \(row.value)"]
        if let badge = row.badgeText, badge != row.value {
            parts.append(badge)
        }
        if let cause = row.cause {
            parts.append("\(Strings.Diagnostics.probableCause): \(cause)")
        }
        if let action = row.action {
            parts.append("\(Strings.Diagnostics.suggestedAction): \(action)")
        }
        return parts.joined(separator: ". ")
    }
}
