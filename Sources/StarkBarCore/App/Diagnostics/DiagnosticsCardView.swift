import AppKit

@MainActor
final class DiagnosticsCardView: NSView {
    let title: String
    private let titleLabel: NSTextField
    private let headerBadge = StatusBadgeView()
    private let bodyStack = NSStackView()
    private(set) var rowViews: [DiagnosticsRowView] = []
    private var shownCard: DiagnosticsViewModel.Card?

    init(title: String, symbols: [String], tint: NSColor, accessory: NSView? = nil, body: NSView? = nil) {
        self.title = title
        titleLabel = PreferencesStyle.sectionHeader(title)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let tile = SymbolTileView(symbols: symbols, tint: tint, side: PreferencesStyle.Metrics.rowTileSide)
        headerBadge.isHidden = true
        headerBadge.setAccessibilityElement(false)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        var headerViews: [NSView] = [tile, titleLabel, headerBadge]
        if let accessory {
            headerViews.append(accessory)
        }
        let header = NSStackView(views: headerViews)
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = PreferencesStyle.Spacing.m
        header.translatesAutoresizingMaskIntoConstraints = false
        let headerContainer = NSView()
        headerContainer.translatesAutoresizingMaskIntoConstraints = false
        headerContainer.addSubview(header)
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor, constant: PreferencesStyle.Metrics.rowHorizontalPadding),
            header.trailingAnchor.constraint(equalTo: headerContainer.trailingAnchor, constant: -PreferencesStyle.Metrics.rowHorizontalPadding),
            header.centerYAnchor.constraint(equalTo: headerContainer.centerYAnchor),
            headerContainer.heightAnchor.constraint(equalToConstant: DiagnosticsStyle.Metrics.cardHeaderHeight)
        ])

        bodyStack.orientation = .vertical
        bodyStack.alignment = .leading
        bodyStack.spacing = 0
        bodyStack.translatesAutoresizingMaskIntoConstraints = false

        let group = PreferencesGroupView(rows: [headerContainer, bodyStack])
        addSubview(group)
        NSLayoutConstraint.activate([
            group.topAnchor.constraint(equalTo: topAnchor),
            group.bottomAnchor.constraint(equalTo: bottomAnchor),
            group.leadingAnchor.constraint(equalTo: leadingAnchor),
            group.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])

        titleLabel.setAccessibilityElement(false)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(title)

        if let body {
            setBody(body)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var headerBadgeText: String? {
        headerBadge.isHidden ? nil : headerBadge.text
    }

    var headerBadgeLevel: StatusLevel? {
        headerBadge.isHidden ? nil : headerBadge.level
    }

    func setBody(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        bodyStack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: bodyStack.widthAnchor).isActive = true
    }

    func apply(_ card: DiagnosticsViewModel.Card) {
        guard card != shownCard else {
            return
        }
        let sameRows = shownCard?.rows.map(\.id) == card.rows.map(\.id)
        shownCard = card
        if let status = card.status {
            headerBadge.isHidden = false
            headerBadge.apply(level: status.level, text: status.title)
        } else {
            headerBadge.isHidden = true
        }
        if sameRows {
            zip(rowViews, card.rows).forEach { $0.apply($1) }
        } else {
            rebuildRows(card.rows)
        }
        let summary = card.status.map { "\(card.title): \($0.title)" } ?? card.title
        setAccessibilityLabel(summary)
    }

    private func rebuildRows(_ rows: [DiagnosticsViewModel.Row]) {
        bodyStack.arrangedSubviews.forEach {
            bodyStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        rowViews = []
        for (index, row) in rows.enumerated() {
            if index > 0 {
                let divider = PreferencesDividerView()
                bodyStack.addArrangedSubview(divider)
                divider.widthAnchor.constraint(equalTo: bodyStack.widthAnchor).isActive = true
            }
            let view = DiagnosticsRowView()
            view.apply(row)
            bodyStack.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: bodyStack.widthAnchor).isActive = true
            rowViews.append(view)
        }
    }
}

@MainActor
final class DiagnosticsGridView: NSView {
    private let stack = NSStackView()
    private var items: [NSView] = []
    private(set) var columns = 2

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = PreferencesStyle.Spacing.m
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func setItems(_ views: [NSView]) {
        items = views
        arrange()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let desired = Self.columns(forWidth: newSize.width)
        if desired != columns, newSize.width > 0 {
            columns = desired
            arrange()
        }
    }

    static func columns(forWidth width: CGFloat) -> Int {
        width >= DiagnosticsStyle.Metrics.twoColumnBreakpoint ? 2 : 1
    }

    private func arrange() {
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        items.forEach { $0.removeFromSuperview() }
        var index = 0
        while index < items.count {
            let slice = Array(items[index..<min(index + columns, items.count)])
            index += columns
            let row = NSStackView(views: slice)
            row.orientation = .horizontal
            row.alignment = .top
            row.distribution = .fillEqually
            row.spacing = PreferencesStyle.Spacing.m
            row.translatesAutoresizingMaskIntoConstraints = false
            for _ in slice.count..<columns {
                let spacer = NSView()
                spacer.translatesAutoresizingMaskIntoConstraints = false
                row.addArrangedSubview(spacer)
            }
            for pair in zip(slice, slice.dropFirst()) {
                let equal = pair.1.heightAnchor.constraint(equalTo: pair.0.heightAnchor)
                equal.priority = .defaultHigh
                equal.isActive = true
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }
}
