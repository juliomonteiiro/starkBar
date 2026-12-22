import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class PreferencesRenderTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func laidOut(_ controller: PreferencesPaneViewController) -> NSView {
        let view = controller.view
        view.frame.size.width = PreferencesStyle.Metrics.windowSize.width - PreferencesStyle.Metrics.sidebarWidth
        view.layoutSubtreeIfNeeded()
        return view
    }

    func testPaneCatalogHasTheSevenPanesWithSymbolsAndTitles() {
        XCTAssertEqual(
            PreferencesPane.allCases.map(\.rawValue),
            ["assistants", "appearance", "behavior", "touch", "stats", "hooks", "advanced"]
        )
        for pane in PreferencesPane.allCases {
            XCTAssertFalse(pane.title.isEmpty, "\(pane)")
            XCTAssertFalse(pane.subtitle.isEmpty, "\(pane)")
            XCTAssertTrue(pane.symbolNames.contains { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }, "\(pane)")
        }
    }

    func testEveryPaneBuildsWithHeaderAndPositiveHeightInBothAppearances() throws {
        let delegate = PreferencesTestDelegate()
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            for pane in PreferencesPane.allCases {
                let controller = pane.makeViewController(host: delegate, loginItem: FakeLoginItem())
                let view = laidOut(controller)
                view.appearance = NSAppearance(named: appearance)
                view.layoutSubtreeIfNeeded()
                XCTAssertGreaterThan(view.fittingSize.height, 150, "\(pane)")
                XCTAssertEqual(controller.headerView?.titleLabel.stringValue, pane.title)
                XCTAssertEqual(controller.headerView?.subtitleLabel.stringValue, pane.subtitle)
                XCTAssertEqual(controller.restoreButton != nil, pane.canRestore, "\(pane)")
            }
        }
    }

    func testOnlyAssistantsAndAppearanceShowThePreviewWithTheTwoRealHolograms() throws {
        let delegate = PreferencesTestDelegate()
        for pane in PreferencesPane.allCases {
            let controller = pane.makeViewController(host: delegate, loginItem: FakeLoginItem())
            _ = laidOut(controller)
            let expectsPreview = pane == .assistants || pane == .appearance
            XCTAssertEqual(controller.previewStrip != nil, expectsPreview, "\(pane)")
            guard expectsPreview else {
                continue
            }
            let holograms = controller.view.descendants(of: HologramView.self)
            XCTAssertEqual(holograms.count, MascotKind.allCases.count, "\(pane)")
            XCTAssertTrue(holograms.allSatisfy { $0.accessibilityLabel()?.isEmpty == false }, "\(pane)")
        }
    }

    func testWindowStructureIsASplitViewWithASourceListAndNoToolbar() throws {
        let delegate = PreferencesTestDelegate()
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem())
        let window = try XCTUnwrap(controller.window)
        let split = try XCTUnwrap(window.contentViewController as? NSSplitViewController)

        XCTAssertNil(window.toolbar)
        XCTAssertEqual(split.splitViewItems.count, 2)
        XCTAssertEqual(split.splitViewItems.first?.behavior, .sidebar)
        XCTAssertEqual(window.contentRect(forFrameRect: window.frame).size, PreferencesStyle.Metrics.windowSize)
        XCTAssertEqual(window.contentMinSize, PreferencesStyle.Metrics.windowMinimumSize)
        XCTAssertEqual(controller.sidebarController.tableView.numberOfRows, PreferencesPane.allCases.count)
        XCTAssertEqual(controller.sidebarController.tableView.style, .sourceList)
    }

    func testSelectingInTheSidebarShowsThePaneInTheScrollableDetail() throws {
        let delegate = PreferencesTestDelegate()
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem())
        for pane in PreferencesPane.allCases {
            controller.select(pane: pane)
            XCTAssertEqual(controller.selectedPane, pane)
            XCTAssertEqual(controller.sidebarController.selectedPane, pane)
            XCTAssertTrue(controller.detailController.current === controller.controller(for: pane))
            XCTAssertEqual(controller.window?.title, pane.title)
        }
        XCTAssertNotNil(controller.detailController.scrollView.documentView)
    }

    func testSidebarSelectionDrivesTheDetail() throws {
        let delegate = PreferencesTestDelegate()
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem())
        let table = controller.sidebarController.tableView
        table.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
        XCTAssertEqual(controller.selectedPane, PreferencesPane.allCases[2])
    }

    func testWindowRendersEveryPaneInBothAppearances() throws {
        let delegate = PreferencesTestDelegate()
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem())
        let window = try XCTUnwrap(controller.window)

        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: appearance)
            for pane in PreferencesPane.allCases {
                controller.select(pane: pane)
                controller.reload()
                window.layoutIfNeeded()
                window.displayIfNeeded()

                let frameView = try XCTUnwrap(window.contentView?.superview)
                let rep = try RenderHelpers.bitmap(of: frameView)
                XCTAssertGreaterThan(rep.pixelsWide, 400)
                XCTAssertGreaterThan(rep.pixelsHigh, 200)
                XCTAssertTrue(RenderHelpers.hasVisibleContrast(rep), "\(pane) \(appearance.rawValue)")
            }
        }
    }
}
