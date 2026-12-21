import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class CaptureGenerationTests: XCTestCase {
    nonisolated static let environmentVariable = "STARKBAR_CAPTURE_DIR"

    nonisolated(unsafe) private var outputDirectory: URL!

    override func setUpWithError() throws {
        let configured = ProcessInfo.processInfo.environment[Self.environmentVariable].flatMap { $0.isEmpty ? nil : $0 }
        try XCTSkipUnless(configured != nil, "captura só com opt-in: defina \(Self.environmentVariable) (Scripts/dev.sh renders)")
        try GraphicalSession.require()
        let path = try XCTUnwrap(configured)
        outputDirectory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    func testRendersEveryPreferencesPaneInBothAppearances() throws {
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
                let name = appearance == .darkAqua ? "dark" : "light"
                try write(RenderHelpers.bitmap(of: frameView), as: "preferences-\(pane.rawValue)-\(name).png")
                try writeFullPane(of: controller, pane: pane, window: window, as: "preferences-\(pane.rawValue)-\(name)-full.png")
                try writeWindowComposite(of: controller, pane: pane, window: window, as: "preferences-\(pane.rawValue)-\(name)-window.png")
            }
        }
    }

    func testRendersTheOnboardingGuideBeforeAndAfterTheSteps() async throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let environment = try FakeOnboardingEnvironment.make(for: self)
            let controller = OnboardingWindowController(viewModel: OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()))
            let window = try XCTUnwrap(controller.window)
            window.appearance = NSAppearance(named: appearance)
            let name = appearance == .darkAqua ? "dark" : "light"

            await controller.viewModel.refresh()
            try writeOnboarding(of: controller, as: "onboarding-start-\(name).png")

            environment.setConfirmation(true)
            controller.viewModel.installHooks(for: .claudeCode)
            controller.viewModel.installHooks(for: .cursor)
            controller.viewModel.runDemo()
            try writeOnboarding(of: controller, as: "onboarding-done-\(name).png")
        }
    }

    private func writeOnboarding(of controller: OnboardingWindowController, as name: String) throws {
        let view = controller.contentController.view
        view.frame.size = NSSize(width: OnboardingViewController.Layout.width, height: controller.contentController.preferredContentHeight)
        view.layoutSubtreeIfNeeded()
        let rep = try RenderHelpers.bitmap(of: view)
        try write(onWindowBackground: [(rep, .zero)], size: view.bounds.size, appearance: controller.window?.appearance, as: name)
    }

    func testRendersEveryMascotState() throws {
        for mascot in MascotKind.allCases {
            for state in [AssistantState.thinking, .working, .waiting, .completed, .error] {
                let view = mascot.makeHologramView()
                view.frame = NSRect(x: 0, y: 0, width: 36, height: 30)
                view.apply(state: state)
                view.setPresented(true, animated: false)
                view.layoutSubtreeIfNeeded()
                try write(RenderHelpers.bitmap(of: view), as: "mascot-\(mascot.rawValue)-\(state.rawValue).png")
            }
        }
    }

    func testRendersTheDiagnosticsWindowInHealthyAndProblemStates() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].displayName = "Claude"
        let scenarios: [(String, DiagnosticsContent)] = [
            ("healthy", DiagnosticsFactory.content(preferences: preferences) {
                $0.names = AgentNames(preferences: preferences)
                $0.events = DiagnosticsFactory.events(14)
                $0.lanes = [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .idle)]
                $0.sessions = [DiagnosticsFactory.session("0123456789abcdef"), DiagnosticsFactory.session("ffeeddccbbaa9988", source: .cursor, state: .idle)]
            }),
            ("problems", DiagnosticsFactory.content(preferences: preferences) {
                $0.names = AgentNames(preferences: preferences)
                $0.events = DiagnosticsFactory.events(5)
                $0.serverState = .failed("endereço em uso")
                $0.claudeOutdated = true
                $0.cursorInstalled = false
                $0.controlStrip = false
                $0.sip = false
                $0.lanes = [AgentLane(mascot: .jarvis, state: .waiting), AgentLane(mascot: .ultron, state: .error)]
            }),
            ("empty", DiagnosticsFactory.content { $0.sip = nil })
        ]
        for appearance in [NSAppearance.Name.darkAqua, .aqua] {
            for (name, content) in scenarios {
                let controller = DiagnosticWindowController()
                let window = try XCTUnwrap(controller.window)
                window.appearance = NSAppearance(named: appearance)
                controller.update(content)
                window.layoutIfNeeded()
                window.contentView?.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                let suffix = appearance == .darkAqua ? "dark" : "light"
                try write(RenderHelpers.bitmap(of: try XCTUnwrap(window.contentView)), as: "diagnostics-\(name)-\(suffix).png")
                try writeFullDiagnostics(of: controller, window: window, as: "diagnostics-\(name)-\(suffix)-full.png")
                let scroll = controller.contentController.scrollView
                let documentHeight = scroll.documentView?.frame.height ?? 0
                scroll.contentView.scroll(to: NSPoint(x: 0, y: max(documentHeight - scroll.contentView.bounds.height, 0)))
                scroll.reflectScrolledClipView(scroll.contentView)
                window.displayIfNeeded()
                try write(RenderHelpers.bitmap(of: try XCTUnwrap(window.contentView)), as: "diagnostics-\(name)-\(suffix)-bottom.png")
            }
        }
        let narrow = DiagnosticWindowController()
        let window = try XCTUnwrap(narrow.window)
        window.setContentSize(DiagnosticsStyle.Metrics.windowMinimumSize)
        narrow.update(scenarios[1].1)
        window.layoutIfNeeded()
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        try write(RenderHelpers.bitmap(of: try XCTUnwrap(window.contentView)), as: "diagnostics-problems-narrow.png")
    }

    private func writeFullDiagnostics(of controller: DiagnosticWindowController, window: NSWindow, as name: String) throws {
        let content = controller.contentController
        let document = try XCTUnwrap(content.scrollView.documentView)
        document.layoutSubtreeIfNeeded()
        let original = document.frame
        let size = NSSize(width: document.bounds.width, height: max(document.fittingSize.height, 100))
        document.frame = NSRect(origin: .zero, size: size)
        document.layoutSubtreeIfNeeded()
        let rep = try RenderHelpers.bitmap(of: document)
        document.frame = original
        try write(onWindowBackground: [(rep, .zero)], size: size, appearance: window.appearance, as: name)
    }

    private func writeFullPane(of controller: PreferencesWindowController, pane: PreferencesPane, window: NSWindow, as name: String) throws {
        let view = try XCTUnwrap(controller.controller(for: pane)?.view)
        let width = view.bounds.width
        view.layoutSubtreeIfNeeded()
        let height = max(view.fittingSize.height, 100)
        let originalFrame = view.frame
        view.frame = NSRect(x: 0, y: 0, width: width, height: height)
        view.layoutSubtreeIfNeeded()
        let content = try RenderHelpers.bitmap(of: view)
        view.frame = originalFrame
        try write(onWindowBackground: [(content, NSPoint(x: 0, y: 0))], size: NSSize(width: width, height: height), appearance: window.appearance, as: name)
    }

    private func writeWindowComposite(of controller: PreferencesWindowController, pane: PreferencesPane, window: NSWindow, as name: String) throws {
        let size = PreferencesStyle.Metrics.windowSize
        let sidebarWidth = PreferencesStyle.Metrics.sidebarWidth
        let table = controller.sidebarController.tableView
        let tableFrame = table.frame
        table.frame = NSRect(x: 0, y: 0, width: sidebarWidth, height: size.height)
        table.tableColumns.first?.width = sidebarWidth
        table.layoutSubtreeIfNeeded()
        let sidebarRep = try RenderHelpers.bitmap(of: table)
        table.frame = tableFrame

        let view = try XCTUnwrap(controller.controller(for: pane)?.view)
        let originalFrame = view.frame
        view.frame = NSRect(x: 0, y: 0, width: size.width - sidebarWidth, height: 100)
        view.layoutSubtreeIfNeeded()
        let height = max(view.fittingSize.height, 100)
        view.frame = NSRect(x: 0, y: 0, width: size.width - sidebarWidth, height: height)
        view.layoutSubtreeIfNeeded()
        let paneRep = try RenderHelpers.bitmap(of: view)
        view.frame = originalFrame

        try write(
            onWindowBackground: [
                (sidebarRep, NSPoint(x: 0, y: 0)),
                (paneRep, NSPoint(x: sidebarWidth, y: size.height - height))
            ],
            size: size,
            appearance: window.appearance,
            as: name
        )
    }

    private func write(onWindowBackground layers: [(NSBitmapImageRep, NSPoint)], size: NSSize, appearance: NSAppearance?, as name: String) throws {
        let image = NSImage(size: size)
        image.lockFocus()
        (appearance ?? NSAppearance(named: .aqua))?.performAsCurrentDrawingAppearance {
            let isDark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            NSColor(white: isDark ? 0.118 : 0.925, alpha: 1).setFill()
            NSRect(origin: .zero, size: size).fill()
            for (rep, origin) in layers {
                let layer = NSImage(size: rep.size)
                layer.addRepresentation(rep)
                layer.draw(in: NSRect(origin: origin, size: rep.size), from: .zero, operation: .sourceOver, fraction: 1)
            }
        }
        image.unlockFocus()
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        let rep = try XCTUnwrap(NSBitmapImageRep(data: tiff))
        try write(rep, as: name)
    }

    private func write(_ rep: NSBitmapImageRep, as name: String) throws {
        try RenderHelpers.png(of: rep).write(to: outputDirectory.appendingPathComponent(name))
    }
}
