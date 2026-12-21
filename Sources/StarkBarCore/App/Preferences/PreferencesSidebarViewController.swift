import AppKit

@MainActor
final class PreferencesSidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private static let cellIdentifier = NSUserInterfaceItemIdentifier("PreferencesSidebarCell")

    let tableView = NSTableView()
    var onSelect: ((PreferencesPane) -> Void)?
    private let panes = PreferencesPane.allCases
    private var isSelectingProgrammatically = false

    override func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("pane"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.style = .sourceList
        tableView.rowSizeStyle = .custom
        tableView.rowHeight = PreferencesStyle.Metrics.sidebarRowHeight
        tableView.allowsEmptySelection = false
        tableView.allowsMultipleSelection = false
        tableView.floatsGroupRows = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.setAccessibilityLabel(Strings.Panes.sidebarAccessibilityLabel)

        let scroll = NSScrollView()
        scroll.documentView = tableView
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        view = scroll
    }

    func select(_ pane: PreferencesPane) {
        guard let row = panes.firstIndex(of: pane) else {
            return
        }
        isSelectingProgrammatically = true
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        isSelectingProgrammatically = false
    }

    var selectedPane: PreferencesPane? {
        panes.indices.contains(tableView.selectedRow) ? panes[tableView.selectedRow] : nil
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        panes.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let pane = panes[row]
        let cell = NSTableCellView()
        cell.identifier = Self.cellIdentifier

        let tile = SymbolTileView(symbols: pane.symbolNames, tint: pane.tint, side: PreferencesStyle.Metrics.sidebarTileSide)
        let label = NSTextField(labelWithString: pane.title)
        label.font = PreferencesStyle.Typography.rowTitle
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.textField = label
        cell.addSubview(tile)
        cell.addSubview(label)
        NSLayoutConstraint.activate([
            tile.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: PreferencesStyle.Spacing.xs),
            tile.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: tile.trailingAnchor, constant: PreferencesStyle.Spacing.s + 2),
            label.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -PreferencesStyle.Spacing.xs),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        cell.setAccessibilityElement(true)
        cell.setAccessibilityLabel(pane.title)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isSelectingProgrammatically, let pane = selectedPane else {
            return
        }
        onSelect?(pane)
    }
}
