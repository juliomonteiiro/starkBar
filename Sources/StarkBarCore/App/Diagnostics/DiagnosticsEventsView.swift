import AppKit

@MainActor
final class DiagnosticsEventsView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private enum Column: String, CaseIterable {
        case time
        case agent
        case event

        var title: String {
            switch self {
            case .time:
                return Strings.Diagnostics.eventsTimeColumn
            case .agent:
                return Strings.Diagnostics.eventsAgentColumn
            case .event:
                return Strings.Diagnostics.eventsEventColumn
            }
        }

        var identifier: NSUserInterfaceItemIdentifier {
            NSUserInterfaceItemIdentifier(rawValue)
        }
    }

    let tableView = NSTableView()
    let scrollView = NSScrollView()
    let filterPopUp: NSPopUpButton
    private let emptyLabel = PreferencesStyle.detailLabel()
    private let footerLabel = PreferencesStyle.footerLabel(Strings.Diagnostics.eventsFooter)
    private(set) var allEvents: [RecentEvent] = []
    private(set) var displayedEvents: [RecentEvent] = []
    private(set) var filter: MascotKind?
    private var names = AgentNames.standard
    private var timeZone = TimeZone.current

    init(timeZone: TimeZone = .current) {
        self.timeZone = timeZone
        filterPopUp = NSPopUpButton(frame: .zero, pullsDown: false)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        configureFilter()
        configureTable()

        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.setAccessibilityElement(false)
        footerLabel.translatesAutoresizingMaskIntoConstraints = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(scrollView)
        addSubview(emptyLabel)
        addSubview(footerLabel)

        let inset = PreferencesStyle.Metrics.rowHorizontalPadding
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.heightAnchor.constraint(equalToConstant: DiagnosticsStyle.Metrics.eventsTableHeight),
            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: scrollView.widthAnchor, constant: -inset * 4),
            footerLabel.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: PreferencesStyle.Spacing.s),
            footerLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            footerLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            footerLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -PreferencesStyle.Spacing.m)
        ])
        updateEmptyState()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var isShowingEmptyState: Bool {
        !emptyLabel.isHidden
    }

    var emptyStateText: String {
        emptyLabel.stringValue
    }

    var filterTitles: [String] {
        filterPopUp.itemTitles
    }

    func cellText(row: Int, column: String) -> String? {
        guard let identifier = Column(rawValue: column), displayedEvents.indices.contains(row) else {
            return nil
        }
        return text(for: displayedEvents[row], column: identifier).string
    }

    func apply(events: [RecentEvent], names: AgentNames, timeZone: TimeZone? = nil) {
        let timeZone = timeZone ?? self.timeZone
        guard events != allEvents || names != self.names || timeZone != self.timeZone else {
            return
        }
        let namesChanged = names != self.names
        self.names = names
        self.timeZone = timeZone
        if namesChanged {
            refreshFilterTitles()
        }
        let previousTop = displayedEvents.first?.id
        allEvents = events
        reloadDisplayed(previousTopID: previousTop)
    }

    func setFilter(_ mascot: MascotKind?) {
        guard mascot != filter else {
            return
        }
        filter = mascot
        filterPopUp.selectItem(at: mascot.flatMap { MascotKind.allCases.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
        reloadDisplayed(previousTopID: nil)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        displayedEvents.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn, let column = Column(rawValue: tableColumn.identifier.rawValue), displayedEvents.indices.contains(row) else {
            return nil
        }
        let cell = (tableView.makeView(withIdentifier: column.identifier, owner: self) as? NSTableCellView) ?? makeCell(column)
        cell.textField?.attributedStringValue = text(for: displayedEvents[row], column: column)
        return cell
    }

    private func configureFilter() {
        filterPopUp.controlSize = .small
        filterPopUp.target = self
        filterPopUp.action = #selector(filterChanged)
        filterPopUp.setAccessibilityLabel(Strings.Diagnostics.eventsFilterLabel)
        filterPopUp.widthAnchor.constraint(equalToConstant: DiagnosticsStyle.Metrics.filterWidth).isActive = true
        refreshFilterTitles()
    }

    private func configureTable() {
        for column in Column.allCases {
            let tableColumn = NSTableColumn(identifier: column.identifier)
            tableColumn.title = column.title
            switch column {
            case .time:
                tableColumn.width = DiagnosticsStyle.Metrics.timeColumnWidth
                tableColumn.minWidth = DiagnosticsStyle.Metrics.timeColumnWidth
                tableColumn.maxWidth = DiagnosticsStyle.Metrics.timeColumnWidth
            case .agent:
                tableColumn.width = DiagnosticsStyle.Metrics.agentColumnWidth
                tableColumn.minWidth = DiagnosticsStyle.Metrics.agentColumnWidth * 0.7
            case .event:
                tableColumn.width = 320
                tableColumn.minWidth = 160
            }
            tableView.addTableColumn(tableColumn)
        }
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        tableView.rowHeight = DiagnosticsStyle.Metrics.eventRowHeight
        tableView.backgroundColor = .clear
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.gridStyleMask = []
        tableView.selectionHighlightStyle = .regular
        tableView.allowsMultipleSelection = true
        tableView.allowsColumnReordering = false
        tableView.allowsColumnSelection = false
        tableView.intercellSpacing = NSSize(width: PreferencesStyle.Spacing.s, height: 0)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.setAccessibilityLabel(Strings.Diagnostics.eventsTableLabel)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.setAccessibilityLabel(Strings.Diagnostics.eventsTableLabel)
    }

    private func refreshFilterTitles() {
        let selected = filterPopUp.indexOfSelectedItem
        filterPopUp.removeAllItems()
        filterPopUp.addItem(withTitle: Strings.Diagnostics.eventsFilterAll)
        MascotKind.allCases.forEach { filterPopUp.addItem(withTitle: names.name(for: $0)) }
        filterPopUp.selectItem(at: max(selected, 0))
    }

    @objc private func filterChanged() {
        let index = filterPopUp.indexOfSelectedItem
        let mascot = index >= 1 && index <= MascotKind.allCases.count ? MascotKind.allCases[index - 1] : nil
        guard mascot != filter else {
            return
        }
        filter = mascot
        reloadDisplayed(previousTopID: nil)
    }

    private func reloadDisplayed(previousTopID: Int?) {
        let next = filter.map { mascot in allEvents.filter { $0.mascot == mascot } } ?? allEvents
        guard next != displayedEvents else {
            updateEmptyState()
            return
        }
        let selectedIDs = Set(tableView.selectedRowIndexes.compactMap { displayedEvents.indices.contains($0) ? displayedEvents[$0].id : nil })
        let clip = scrollView.contentView
        let offset = clip.bounds.origin.y
        let inserted = previousTopID.map { top in next.prefix { $0.id > top }.count } ?? 0

        displayedEvents = next
        tableView.reloadData()
        let rows = IndexSet(next.enumerated().filter { selectedIDs.contains($0.element.id) }.map(\.offset))
        tableView.selectRowIndexes(rows, byExtendingSelection: false)
        if offset > 0, inserted > 0 {
            clip.scroll(to: NSPoint(x: 0, y: offset + CGFloat(inserted) * (tableView.rowHeight + tableView.intercellSpacing.height)))
            scrollView.reflectScrolledClipView(clip)
        }
        updateEmptyState()
    }

    private func updateEmptyState() {
        emptyLabel.isHidden = !displayedEvents.isEmpty
        emptyLabel.stringValue = allEvents.isEmpty ? Strings.Diagnostics.eventsEmpty : Strings.Diagnostics.eventsEmptyFiltered
    }

    private func makeCell(_ column: Column) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = column.identifier
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(field)
        cell.textField = field
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: PreferencesStyle.Spacing.xs),
            field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -PreferencesStyle.Spacing.xs),
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private func text(for event: RecentEvent, column: Column) -> NSAttributedString {
        switch column {
        case .time:
            return NSAttributedString(string: DiagnosticsFormat.time(event.date, timeZone: timeZone), attributes: [
                .font: PreferencesStyle.Typography.readout,
                .foregroundColor: PreferencesStyle.Colors.secondaryText
            ])
        case .agent:
            let result = NSMutableAttributedString(string: "● ", attributes: [
                .font: PreferencesStyle.Typography.rowDetail,
                .foregroundColor: MascotPalette.satellite(for: event.mascot)
            ])
            result.append(NSAttributedString(
                string: Strings.Diagnostics.agentLabel(name: names.name(for: event.mascot), isTest: event.isTest),
                attributes: [.font: PreferencesStyle.Typography.sectionHeader, .foregroundColor: PreferencesStyle.Colors.text]
            ))
            return result
        case .event:
            return NSAttributedString(string: DiagnosticsFormat.eventDescription(event), attributes: [
                .font: PreferencesStyle.Typography.rowTitle,
                .foregroundColor: Self.color(for: event.kind)
            ])
        }
    }

    private static func color(for kind: AssistantEventKind) -> NSColor {
        switch kind {
        case .toolFailed, .turnFailed:
            return PreferencesStyle.Colors.dangerText
        case .permissionRequested:
            return PreferencesStyle.Colors.warningText
        default:
            return PreferencesStyle.Colors.text
        }
    }
}
