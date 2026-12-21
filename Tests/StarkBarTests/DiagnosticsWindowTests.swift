import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class DiagnosticsWindowTests: XCTestCase {
    private typealias RowID = DiagnosticsViewModel.RowID

    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func makeController(
        size: NSSize = DiagnosticsStyle.Metrics.windowSize,
        appearance: NSAppearance.Name = .darkAqua
    ) throws -> (DiagnosticWindowController, NSWindow) {
        let controller = DiagnosticWindowController()
        let window = try XCTUnwrap(controller.window)
        window.appearance = NSAppearance(named: appearance)
        window.setContentSize(size)
        layOut(window)
        return (controller, window)
    }

    private func layOut(_ window: NSWindow) {
        window.contentView?.layoutSubtreeIfNeeded()
        window.layoutIfNeeded()
        window.contentView?.layoutSubtreeIfNeeded()
    }

    func testWindowStructureIsAHeaderAScrollableGridTheEventsFeedAndAnActionBar() throws {
        let (controller, window) = try makeController()
        let content = controller.contentController
        XCTAssertEqual(window.title, Strings.Diagnostics.windowTitle)
        XCTAssertEqual(window.contentMinSize, DiagnosticsStyle.Metrics.windowMinimumSize)
        XCTAssertEqual(window.contentRect(forFrameRect: window.frame).size, DiagnosticsStyle.Metrics.windowSize)
        XCTAssertEqual(window.appearance?.name, .darkAqua)
        XCTAssertTrue(window.isReleasedWhenClosed == false)

        XCTAssertTrue(content.scrollView.documentView != nil)
        XCTAssertTrue(content.view.allDescendants.contains(content.scrollView))
        XCTAssertEqual(Set(content.cardViews.keys), Set(DiagnosticsViewModel.Card.ID.allCases))
        XCTAssertNotNil(content.simulatorCard)
        XCTAssertNotNil(content.eventsCard)
        XCTAssertEqual(content.eventsView.tableView.tableColumns.map(\.title), [
            Strings.Diagnostics.eventsTimeColumn, Strings.Diagnostics.eventsAgentColumn, Strings.Diagnostics.eventsEventColumn
        ])
        XCTAssertEqual(content.headerView.cells.count, MascotKind.allCases.count)
        XCTAssertEqual(content.headerView.descendants(of: HologramView.self).count, MascotKind.allCases.count)
    }

    func testActionBarHasEveryActionAndTheReportOnesStartDisabled() throws {
        let (controller, _) = try makeController()
        let bar = try XCTUnwrap(controller.contentController.actionBar)
        let titles = Set(bar.descendants(of: NSButton.self).map(\.title))
        for title in [
            Strings.Diagnostics.copyReport, Strings.Diagnostics.saveReport, Strings.Diagnostics.showOnTouchBar,
            Strings.Diagnostics.previewHooks, Strings.Diagnostics.reinstallHooks, Strings.Diagnostics.refresh
        ] {
            XCTAssertTrue(titles.contains(title), title)
        }
        XCTAssertFalse(bar.copyButton.isEnabled)
        XCTAssertFalse(bar.saveButton.isEnabled)
        XCTAssertTrue(bar.refreshButton.isEnabled)

        controller.update(DiagnosticsFactory.content())
        XCTAssertTrue(bar.copyButton.isEnabled)
        XCTAssertTrue(bar.saveButton.isEnabled)
    }

    func testApplyShowsTheOverallStatusTheCardsAndTheRows() throws {
        let (controller, window) = try makeController()
        controller.update(DiagnosticsFactory.content {
            $0.serverState = .failed("porta ocupada")
            $0.claudeOutdated = true
        })
        layOut(window)
        let content = controller.contentController

        XCTAssertEqual(content.headerView.headline, Strings.Diagnostics.Headline.serverFailed)
        XCTAssertEqual(content.headerView.badgeText, Strings.Diagnostics.statusError)
        XCTAssertTrue(content.headerView.detail.contains(Strings.Diagnostics.Cause.serverFailed))

        let server = try XCTUnwrap(content.cardViews[.server])
        XCTAssertEqual(server.headerBadgeText, Strings.Diagnostics.statusError)
        XCTAssertEqual(server.headerBadgeLevel, .error)
        let stateRow = try XCTUnwrap(server.rowViews.first { $0.row?.id == RowID.serverState })
        XCTAssertTrue(stateRow.isProblemVisible)
        XCTAssertTrue(stateRow.problemText.contains(Strings.Diagnostics.probableCause))
        XCTAssertTrue(stateRow.problemText.contains(Strings.Diagnostics.suggestedAction))
        XCTAssertEqual(stateRow.badgeView.text, Strings.Diagnostics.Value.failedBadge)

        let hooks = try XCTUnwrap(content.cardViews[.hooks])
        XCTAssertEqual(hooks.headerBadgeLevel, .attention)
        let claude = try XCTUnwrap(hooks.rowViews.first { $0.row?.id == RowID.claudeHooks })
        XCTAssertEqual(claude.badgeView.text, Strings.Diagnostics.Value.outdated)

        let touchBar = try XCTUnwrap(content.cardViews[.touchBar])
        let hardware = try XCTUnwrap(touchBar.rowViews.first { $0.row?.id == RowID.hardware })
        XCTAssertFalse(hardware.isProblemVisible)
    }

    func testHologramPreviewFollowsNamesOrderAndLanes() throws {
        let (controller, _) = try makeController()
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].displayName = "Claude"
        preferences.appearance.agentOrder = [.ultron, .jarvis]
        controller.update(DiagnosticsFactory.content(preferences: preferences) {
            $0.names = AgentNames(preferences: preferences)
            $0.lanes = [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .inactive)]
        })
        let header = controller.contentController.headerView
        XCTAssertEqual(header.displayedOrder, [.ultron, .jarvis] + MascotKind.introducedInSchemaVersion4)
        XCTAssertEqual(header.cells[.jarvis]?.displayedName, "Claude")
        XCTAssertTrue(header.accessibilityLabel()?.contains(header.headline) == true)
    }

    func testReapplyingTheSameContentKeepsRowViewsAndSelection() throws {
        let (controller, window) = try makeController()
        let events = DiagnosticsFactory.events(10)
        let content = DiagnosticsFactory.content { $0.events = events }
        controller.update(content)
        layOut(window)
        let table = controller.contentController.eventsView.tableView
        table.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
        let rowViews = try XCTUnwrap(controller.contentController.cardViews[.server]).rowViews

        controller.update(content)
        XCTAssertEqual(table.selectedRow, 3)
        XCTAssertEqual(try XCTUnwrap(controller.contentController.cardViews[.server]).rowViews.map(ObjectIdentifier.init), rowViews.map(ObjectIdentifier.init))

        controller.update(DiagnosticsFactory.content { $0.events = events; $0.serverState = .stopped })
        XCTAssertEqual(table.selectedRow, 3)
        let afterChange = try XCTUnwrap(controller.contentController.cardViews[.server]).rowViews
        XCTAssertEqual(afterChange.map(ObjectIdentifier.init), rowViews.map(ObjectIdentifier.init), "mesmas linhas, atualizadas no lugar")
        XCTAssertEqual(afterChange.first?.valueText, Strings.Diagnostics.Value.stopped)
    }

    func testNewEventsKeepTheSelectionOnTheSameEvent() throws {
        let (controller, window) = try makeController()
        let events = DiagnosticsFactory.events(8)
        controller.update(DiagnosticsFactory.content { $0.events = events })
        layOut(window)
        let view = controller.contentController.eventsView
        view.tableView.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
        let selectedID = view.displayedEvents[2].id

        var log = RecentEventLog()
        log.record(EventFactory.make(.turnCompleted, session: "novo"))
        let newer = RecentEvent(
            id: 999, date: EventFactory.epoch.addingTimeInterval(100), source: .claudeCode, kind: .turnCompleted,
            sessionShort: "novo", toolName: nil, isTest: false
        )
        controller.updateEvents([newer] + events, names: .standard)
        XCTAssertEqual(view.displayedEvents.first?.id, 999)
        XCTAssertEqual(view.tableView.selectedRow, 3)
        XCTAssertEqual(view.displayedEvents[view.tableView.selectedRow].id, selectedID)
    }

    func testEventsFeedShowsTimeAgentAndEventAndFiltersByAgent() throws {
        let (controller, window) = try makeController()
        let events = DiagnosticsFactory.events(6)
        controller.update(DiagnosticsFactory.content { $0.events = events })
        layOut(window)
        let view = controller.contentController.eventsView

        XCTAssertFalse(view.isShowingEmptyState)
        XCTAssertEqual(view.tableView.numberOfRows, 6)
        XCTAssertEqual(view.cellText(row: 0, column: "time"), "08:00:05")
        XCTAssertTrue(try XCTUnwrap(view.cellText(row: 0, column: "event")).contains("Ferramenta concluída · Bash"))
        XCTAssertEqual(view.filterTitles.first, Strings.Diagnostics.eventsFilterAll)
        XCTAssertEqual(view.filterTitles.count, MascotKind.allCases.count + 1)

        view.setFilter(.ultron)
        XCTAssertTrue(view.displayedEvents.allSatisfy { $0.mascot == .ultron })
        XCTAssertEqual(view.tableView.numberOfRows, view.displayedEvents.count)
        view.setFilter(nil)
        XCTAssertEqual(view.tableView.numberOfRows, 6)
    }

    func testEmptyFeedExplainsItselfAndTheFilterHasItsOwnMessage() throws {
        let (controller, _) = try makeController()
        controller.update(DiagnosticsFactory.content())
        let view = controller.contentController.eventsView
        XCTAssertTrue(view.isShowingEmptyState)
        XCTAssertEqual(view.emptyStateText, Strings.Diagnostics.eventsEmpty)

        let events = DiagnosticsFactory.events(1)
        controller.update(DiagnosticsFactory.content { $0.events = events })
        view.setFilter(MascotKind.allCases.first { $0 != events[0].mascot })
        XCTAssertTrue(view.isShowingEmptyState)
        XCTAssertEqual(view.emptyStateText, Strings.Diagnostics.eventsEmptyFiltered)
    }

    func testGridIsResponsiveBetweenOneAndTwoColumns() throws {
        XCTAssertEqual(DiagnosticsGridView.columns(forWidth: 899), 2)
        XCTAssertEqual(DiagnosticsGridView.columns(forWidth: DiagnosticsStyle.Metrics.twoColumnBreakpoint), 2)
        XCTAssertEqual(DiagnosticsGridView.columns(forWidth: DiagnosticsStyle.Metrics.twoColumnBreakpoint - 1), 1)

        let (wide, wideWindow) = try makeController(size: DiagnosticsStyle.Metrics.windowSize)
        wide.update(DiagnosticsFactory.content())
        layOut(wideWindow)
        XCTAssertEqual(wide.contentController.gridView.columns, 2)

        let (narrow, narrowWindow) = try makeController(size: DiagnosticsStyle.Metrics.windowMinimumSize)
        narrow.update(DiagnosticsFactory.content())
        layOut(narrowWindow)
        XCTAssertEqual(narrowWindow.contentRect(forFrameRect: narrowWindow.frame).width, DiagnosticsStyle.Metrics.windowMinimumSize.width)
        XCTAssertTrue(narrow.contentController.actionBar.isCompact)
        XCTAssertFalse(wide.contentController.actionBar.isCompact)
        let bar: DiagnosticsActionBar = try XCTUnwrap(narrow.contentController.actionBar)
        XCTAssertTrue(bar.descendants(of: NSButton.self).allSatisfy { $0.frame.maxX <= bar.bounds.maxX && $0.frame.minX >= 0 || $0.isHidden })
        XCTAssertEqual(narrow.contentController.gridView.columns, 1)
    }

    func testCardsOnTheSameGridRowHaveTheSameHeight() throws {
        let (controller, window) = try makeController()
        controller.update(DiagnosticsFactory.content { $0.sessions = [DiagnosticsFactory.session("abc")] })
        layOut(window)
        let cards = controller.contentController.cardViews
        XCTAssertEqual(try XCTUnwrap(cards[.touchBar]).frame.height, try XCTUnwrap(cards[.server]).frame.height, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(cards[.hooks]).frame.height, try XCTUnwrap(cards[.environment]).frame.height, accuracy: 1)
    }

    func testSimulatorReportsTheChosenTargetAndState() throws {
        let (controller, _) = try makeController()
        controller.update(DiagnosticsFactory.content())
        let simulator = controller.contentController.simulatorView
        var requests: [(AssistantState, MascotKind?)] = []
        let delegate = RecordingDiagnosticDelegate()
        controller.actionDelegate = delegate
        simulator.onSimulate = { requests.append(($0, $1)) }

        XCTAssertNil(simulator.selectedMascot, "o padrão simula todos os agentes")
        try XCTUnwrap(simulator.button(for: .waiting)).performClick(nil)
        simulator.targetControl.selectedSegment = 0
        try XCTUnwrap(simulator.button(for: .error)).performClick(nil)
        XCTAssertEqual(requests.map(\.0), [.waiting, .error])
        XCTAssertNil(requests[0].1)
        XCTAssertEqual(requests[1].1, MascotKind.allCases[0])
        XCTAssertEqual(simulator.stateButtons.count, DiagnosticsSimulatorView.states.count)
    }

    func testButtonsForwardToTheDelegate() throws {
        let (controller, _) = try makeController()
        let delegate = RecordingDiagnosticDelegate()
        controller.actionDelegate = delegate
        controller.update(DiagnosticsFactory.content())
        let bar = try XCTUnwrap(controller.contentController.actionBar)
        [bar.copyButton, bar.saveButton, bar.showButton, bar.previewHooksButton, bar.reinstallHooksButton, bar.refreshButton]
            .forEach { $0.performClick(nil) }
        XCTAssertEqual(delegate.calls, ["copy", "save", "show", "preview", "reinstall", "refresh"])
    }

    func testEverythingInteractiveIsLabelledAndFocusOrderFollowsReadingOrder() throws {
        let (controller, window) = try makeController()
        controller.update(DiagnosticsFactory.content { $0.events = DiagnosticsFactory.events(3) })
        layOut(window)
        let content = controller.contentController
        for card in content.cardViews.values {
            XCTAssertEqual(card.accessibilityLabel()?.isEmpty, false, card.title)
            XCTAssertTrue(card.isAccessibilityElement())
        }
        XCTAssertEqual(content.eventsView.tableView.accessibilityLabel(), Strings.Diagnostics.eventsTableLabel)
        XCTAssertEqual(content.eventsView.filterPopUp.accessibilityLabel(), Strings.Diagnostics.eventsFilterLabel)
        XCTAssertEqual(content.scrollView.accessibilityLabel(), Strings.Diagnostics.contentLabel)
        XCTAssertTrue(content.headerView.descendants(of: HologramView.self).allSatisfy { $0.accessibilityLabel()?.isEmpty == false })
        for button in content.actionBar.descendants(of: NSButton.self) {
            XCTAssertFalse(button.title.isEmpty)
        }
        let simulatorButtons = content.simulatorView.stateButtons
        XCTAssertTrue(simulatorButtons.allSatisfy { $0.accessibilityLabel()?.isEmpty == false })

        let order = content.view.subviews
        let header = try XCTUnwrap(order.firstIndex(of: content.headerView))
        let scroll = try XCTUnwrap(order.firstIndex(of: content.scrollView))
        let bar = try XCTUnwrap(order.firstIndex(of: content.actionBar))
        XCTAssertLessThan(header, scroll)
        XCTAssertLessThan(scroll, bar)
    }

    func testRowAccessibilityCombinesLabelValueAndProblem() throws {
        let (controller, _) = try makeController()
        controller.update(DiagnosticsFactory.content { $0.serverState = .stopped })
        let row = try XCTUnwrap(controller.contentController.cardViews[.server]?.rowViews.first { $0.row?.id == RowID.serverState })
        let label = try XCTUnwrap(row.accessibilityLabel())
        XCTAssertTrue(label.contains(Strings.Diagnostics.state))
        XCTAssertTrue(label.contains(Strings.Diagnostics.Value.stopped))
        XCTAssertTrue(label.contains(Strings.Diagnostics.Cause.serverStopped))
    }

    func testRendersInBothAppearancesWithTheHUDBackgroundAndVisibleContent() throws {
        let directory = try TempHome.make(for: self)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let (controller, window) = try makeController(appearance: appearance)
            controller.update(DiagnosticsFactory.content {
                $0.events = DiagnosticsFactory.events(12)
                $0.claudeOutdated = true
                $0.sessions = [DiagnosticsFactory.session("0123456789abcdef")]
            })
            layOut(window)
            window.displayIfNeeded()
            let frameView = try XCTUnwrap(window.contentView)
            let rep = try RenderHelpers.bitmap(of: frameView)
            XCTAssertEqual(rep.pixelsWide, Int(DiagnosticsStyle.Metrics.windowSize.width) * Int(rep.pixelsWide / Int(frameView.bounds.width)))
            XCTAssertTrue(RenderHelpers.hasVisibleContrast(rep), "\(appearance)")

            let name = appearance == .darkAqua ? "dark" : "light"
            let file = directory.appendingPathComponent("diagnostics-\(name).png")
            try RenderHelpers.png(of: rep).write(to: file)
            XCTAssertGreaterThan(try Data(contentsOf: file).count, 1_000)
            XCTAssertFalse(file.path.contains("Documentation/captures"))
        }
    }

    private func resolved(_ color: NSColor, in appearance: NSAppearance.Name, over background: NSColor? = nil) -> NSColor {
        var result = NSColor.black
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            let rgb = color.usingColorSpace(.deviceRGB) ?? .black
            guard let background = background?.usingColorSpace(.deviceRGB), rgb.alphaComponent < 1 else {
                result = rgb
                return
            }
            let alpha = rgb.alphaComponent
            result = NSColor(
                deviceRed: rgb.redComponent * alpha + background.redComponent * (1 - alpha),
                green: rgb.greenComponent * alpha + background.greenComponent * (1 - alpha),
                blue: rgb.blueComponent * alpha + background.blueComponent * (1 - alpha),
                alpha: 1
            )
        }
        return result
    }

    private func luminance(_ color: NSColor) -> CGFloat {
        func channel(_ value: CGFloat) -> CGFloat {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(color.redComponent) + 0.7152 * channel(color.greenComponent) + 0.0722 * channel(color.blueComponent)
    }

    private func contrast(_ foreground: NSColor, _ background: NSColor) -> CGFloat {
        let (first, second) = (luminance(foreground), luminance(background))
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    func testHUDBackgroundIsDarkInTheWindowsAppearanceAndLightOtherwise() {
        let dark = resolved(DiagnosticsStyle.Colors.hudBackground, in: .darkAqua)
        let light = resolved(DiagnosticsStyle.Colors.hudBackground, in: .aqua)
        XCTAssertLessThan(luminance(dark), 0.02)
        XCTAssertGreaterThan(luminance(light), 0.6)
    }

    func testTextColorsKeepReadableContrastOnTheBackgroundInBothAppearances() {
        for appearance in [NSAppearance.Name.darkAqua, .aqua] {
            let background = resolved(DiagnosticsStyle.Colors.hudBackground, in: appearance)
            let statuses: [DiagnosticsViewModel.Status] = [.ok, .attention, .error]
            let colors = [PreferencesStyle.Colors.text, PreferencesStyle.Colors.secondaryText]
                + statuses.map(DiagnosticsStyle.Colors.text(for:))
            for color in colors {
                let foreground = resolved(color, in: appearance, over: background)
                let minimum: CGFloat = appearance == .darkAqua ? 4.5 : 3.5
                XCTAssertGreaterThanOrEqual(contrast(foreground, background), minimum, "\(appearance) \(color)")
            }
        }
    }

    func testStatusTextColorsAreDistinguishableFromEachOther() {
        let background = resolved(DiagnosticsStyle.Colors.hudBackground, in: .darkAqua)
        let colors = [DiagnosticsViewModel.Status.ok, .attention, .error].map {
            resolved(DiagnosticsStyle.Colors.text(for: $0), in: .darkAqua, over: background)
        }
        XCTAssertGreaterThan(RenderHelpers.distance(colors[0], colors[2]), 0.3)
        XCTAssertGreaterThan(RenderHelpers.distance(colors[1], colors[2]), 0.2)
        XCTAssertGreaterThan(RenderHelpers.distance(colors[0], colors[1]), 0.2)
    }
}

@MainActor
final class RecordingDiagnosticDelegate: DiagnosticWindowDelegate {
    private(set) var calls: [String] = []
    private(set) var simulations: [(AssistantState, MascotKind?)] = []

    func diagnosticWindowDidRequestCopyReport() { calls.append("copy") }
    func diagnosticWindowDidRequestSaveReport() { calls.append("save") }
    func diagnosticWindowDidRequestShowOnTouchBar() { calls.append("show") }
    func diagnosticWindowDidRequestHookPreview() { calls.append("preview") }
    func diagnosticWindowDidRequestHookReinstall() { calls.append("reinstall") }
    func diagnosticWindowDidRequestRefresh() { calls.append("refresh") }
    func diagnosticWindowDidRequestSimulation(_ state: AssistantState, mascot: MascotKind?) { simulations.append((state, mascot)) }
}
