import AppKit

@MainActor
enum PreferencesStyle {
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let control: CGFloat = 6
        static let tile: CGFloat = 7
        static let card: CGFloat = 10
    }

    enum Metrics {
        static let windowSize = NSSize(width: 760, height: 560)
        static let windowMinimumSize = NSSize(width: 700, height: 480)
        static let sidebarWidth: CGFloat = 210
        static let sidebarMinimumWidth: CGFloat = 190
        static let sidebarMaximumWidth: CGFloat = 260
        static let sidebarRowHeight: CGFloat = 34
        static let contentInset: CGFloat = 24
        static let contentMaximumWidth: CGFloat = 620
        static let rowMinimumHeight: CGFloat = 44
        static let rowHorizontalPadding: CGFloat = 14
        static let rowVerticalPadding: CGFloat = 10
        static let controlSpacing: CGFloat = 12
        static let sectionSpacing: CGFloat = 20
        static let sidebarTileSide: CGFloat = 24
        static let rowTileSide: CGFloat = 28
        static let headerTileSide: CGFloat = 44
        static let sliderWidth: CGFloat = 170
        static let numberFieldWidth: CGFloat = 72
        static let textFieldWidth: CGFloat = 180
    }

    enum Typography {
        static var paneTitle: NSFont { NSFont.systemFont(ofSize: 22, weight: .bold) }
        static var paneSubtitle: NSFont { NSFont.systemFont(ofSize: NSFont.systemFontSize) }
        static var sectionHeader: NSFont { NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold) }
        static var rowTitle: NSFont { NSFont.systemFont(ofSize: NSFont.systemFontSize) }
        static var rowDetail: NSFont { NSFont.systemFont(ofSize: NSFont.smallSystemFontSize) }
        static var caption: NSFont { NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium) }
        static var readout: NSFont { NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular) }
        static var path: NSFont { NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular) }
    }

    @MainActor
    enum Colors {
        static let text = NSColor.labelColor
        static let secondaryText = NSColor.secondaryLabelColor
        static let tertiaryText = NSColor.tertiaryLabelColor
        static let separator = NSColor.separatorColor

        static let cardFill = dynamic(light: .controlBackgroundColor, dark: NSColor(white: 1, alpha: 0.07))
        static let cardStroke = NSColor.separatorColor

        static let success = NSColor.systemGreen
        static let warning = NSColor.systemOrange
        static let danger = NSColor.systemRed

        static let successText = dynamic(light: NSColor(srgbRed: 0.09, green: 0.46, blue: 0.19, alpha: 1), dark: .systemGreen)
        static let warningText = dynamic(light: NSColor(srgbRed: 0.62, green: 0.34, blue: 0.0, alpha: 1), dark: .systemOrange)
        static let dangerText = dynamic(light: NSColor(srgbRed: 0.75, green: 0.11, blue: 0.09, alpha: 1), dark: .systemRed)

        nonisolated static func isDark(_ appearance: NSAppearance) -> Bool {
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }

        nonisolated static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
            NSColor(name: nil) { isDark($0) ? dark : light }
        }
    }

    static func titleLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = Typography.rowTitle
        label.textColor = Colors.text
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        return label
    }

    static func detailLabel(_ text: String = "") -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = Typography.rowDetail
        label.textColor = Colors.secondaryText
        label.isSelectable = false
        label.lineBreakMode = .byWordWrapping
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    static func sectionHeader(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = Typography.sectionHeader
        label.textColor = Colors.text
        label.setAccessibilityRole(.staticText)
        return label
    }

    static func footerLabel(_ text: String = "") -> NSTextField {
        let label = detailLabel(text)
        label.isSelectable = true
        return label
    }

    static func button(_ title: String, target: AnyObject?, action: Selector?) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .regular
        return button
    }

    static func iconButton(symbol: String, accessibilityLabel: String, target: AnyObject?, action: Selector?) -> NSButton {
        let button = NSButton(title: "", target: target, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.image = Symbols.image(named: [symbol], accessibilityDescription: accessibilityLabel)
        button.imagePosition = .imageOnly
        button.setAccessibilityLabel(accessibilityLabel)
        return button
    }

    static func switchControl(accessibilityLabel: String, target: AnyObject, action: Selector) -> NSSwitch {
        let control = NSSwitch()
        control.target = target
        control.action = action
        control.setAccessibilityLabel(accessibilityLabel)
        return control
    }

    static func popUp(titles: [String], accessibilityLabel: String, target: AnyObject, action: Selector) -> NSPopUpButton {
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.addItems(withTitles: titles)
        popUp.target = target
        popUp.action = action
        popUp.setAccessibilityLabel(accessibilityLabel)
        return popUp
    }

    static func slider(
        range: ClosedRange<Double>,
        accessibilityLabel: String,
        target: AnyObject?,
        action: Selector?
    ) -> NSSlider {
        let slider = NSSlider(value: range.lowerBound, minValue: range.lowerBound, maxValue: range.upperBound, target: target, action: action)
        slider.isContinuous = true
        slider.controlSize = .regular
        slider.widthAnchor.constraint(equalToConstant: Metrics.sliderWidth).isActive = true
        slider.setAccessibilityLabel(accessibilityLabel)
        return slider
    }

    static func numberField(width: CGFloat, accessibilityLabel: String, target: AnyObject, action: Selector) -> NSTextField {
        let field = NSTextField(string: "")
        field.alignment = .right
        field.widthAnchor.constraint(equalToConstant: width).isActive = true
        field.target = target
        field.action = action
        field.setAccessibilityLabel(accessibilityLabel)
        return field
    }

    static func textField(placeholder: String, accessibilityLabel: String, target: AnyObject, action: Selector) -> NSTextField {
        let field = NSTextField(string: "")
        field.placeholderString = placeholder
        field.widthAnchor.constraint(equalToConstant: Metrics.textFieldWidth).isActive = true
        field.target = target
        field.action = action
        field.cell?.sendsActionOnEndEditing = true
        field.setAccessibilityLabel(accessibilityLabel)
        return field
    }

    static func controlStack(_ views: [NSView], spacing: CGFloat = Spacing.s) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = spacing
        return stack
    }

    static func symbol(_ names: [String], description: String?, pointSize: CGFloat = 15, tint: NSColor? = nil) -> NSImageView {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        let image = Symbols.image(named: names, accessibilityDescription: description)?.withSymbolConfiguration(configuration)
        let view = NSImageView(image: image ?? NSImage())
        view.contentTintColor = tint
        view.imageScaling = .scaleProportionallyDown
        view.setAccessibilityElement(description != nil)
        return view
    }
}

@MainActor
enum Symbols {
    static let fallbackName = "circle"

    static func image(named candidates: [String], accessibilityDescription: String?) -> NSImage? {
        for name in candidates {
            if let image = NSImage(systemSymbolName: name, accessibilityDescription: accessibilityDescription) {
                return image
            }
        }
        return NSImage(systemSymbolName: fallbackName, accessibilityDescription: accessibilityDescription)
    }
}
