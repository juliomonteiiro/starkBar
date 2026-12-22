import XCTest

enum PortableCoreManifest {
    static let sourcesRoot = TestPaths.repositoryRoot.appendingPathComponent("Sources/StarkBarCore", isDirectory: true)

    static let allowedImports: Set<String> = ["Foundation"]

    static let forbiddenSymbols = ["NSWorkspace", "NSApplication", "NSView", "NSColor", "NSWindow", "NWListener", "NWConnection"]

    static let sweptDirectories = ["Agents", "State", "Session", "Hooks", "Stats"]

    static let files: [String] = [
        "Agents/AgentAdapter.swift",
        "Agents/AgentCatalog.swift",
        "Agents/AgentDefinition.swift",
        "Agents/AgentModeInstaller.swift",
        "Agents/AgentPalette.swift",
        "Agents/AgentSource.swift",
        "Agents/IntegrationMode.swift",
        "Agents/MascotKind.swift",
        "Agents/Adapters/ClaudeCodeAdapter.swift",
        "Agents/Adapters/CodexAdapter.swift",
        "Agents/Adapters/CodexNotifyDocument.swift",
        "Agents/Adapters/CodexNotifyInstaller.swift",
        "Agents/Adapters/CodexStrings.swift",
        "Agents/Adapters/CopilotAdapter.swift",
        "Agents/Adapters/CursorAdapter.swift",
        "Agents/Adapters/GeminiAdapter.swift",
        "Agents/Adapters/HookEventNames.swift",
        "Agents/Adapters/SimulatorAdapter.swift",
        "State/AgentLane.swift",
        "State/AssistantState.swift",
        "State/LaneSelector.swift",
        "State/SessionTimeouts.swift",
        "State/StateMachine.swift",
        "State/WaitUrgency.swift",
        "Session/AgentSession.swift",
        "Session/LaneBuilder.swift",
        "Session/SessionManager.swift",
        "Session/SubagentTracker.swift",
        "Hooks/CodexHookEntries.swift",
        "Hooks/CopilotHookEntries.swift",
        "Hooks/GeminiHookEntries.swift",
        "Hooks/HookBackupStore.swift",
        "Hooks/HookCommandLine.swift",
        "Hooks/HookConfigurationManager+Modes.swift",
        "Hooks/HookConfigurationManager.swift",
        "Hooks/HookEntryCatalog.swift",
        "Hooks/HookEventParser.swift",
        "Hooks/HookTarget.swift",
        "Hooks/HookTargetStatus.swift",
        "Hooks/HooksHealth.swift",
        "Core/AccentColor.swift",
        "Core/AgentNames.swift",
        "Core/AgentPreferences.swift",
        "Core/AppearancePreferences.swift",
        "Core/BarPreferences.swift",
        "Core/PreferencesArchive.swift",
        "Core/PreferencesCoding.swift",
        "Core/PreferencesSection.swift",
        "Core/PreferencesValidation.swift",
        "Core/PresentationPreferences.swift",
        "Core/StarkBarPreferences.swift",
        "Core/StatsPreferences.swift",
        "Core/TapPreferences.swift",
        "Core/TimeSource.swift",
        "Core/TouchBarPreferences.swift",
        "Stats/MetricReading.swift",
        "Stats/MetricUnavailableReason.swift",
        "Stats/MetricsHistory.swift",
        "Stats/MetricsSampling.swift",
        "Stats/MetricsSnapshot.swift",
        "Stats/StatsFormatting.swift",
        "Stats/SystemMetric.swift",
        "Stats/ThresholdPolicy.swift",
        "Server/HTTPRequest.swift",
        "Server/RequestValidator.swift",
        "Integration/TouchBarRecoveryPolicy.swift",
        "Diagnostics/CompatibilityModels.swift",
        "App/Presentation/PresentationResolution.swift",
        "App/Presentation/MenuBarModel.swift"
    ]
}

enum PortableCoreChecker {
    static func violations(in url: URL, relativeTo root: URL) -> [String] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            return ["\(relativePath(url, root)): arquivo ilegível ou ausente"]
        }
        var found: [String] = []
        for (offset, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let module = importedModule(in: trimmed), !PortableCoreManifest.allowedImports.contains(module) {
                found.append("\(relativePath(url, root)):\(offset + 1): importa \(module)")
            }
            for symbol in PortableCoreManifest.forbiddenSymbols where trimmed.contains(symbol) {
                found.append("\(relativePath(url, root)):\(offset + 1): usa \(symbol)")
            }
        }
        return found
    }

    static func importedModule(in line: String) -> String? {
        var words = line.split(separator: " ").map(String.init)
        while let first = words.first, first.hasPrefix("@") || first == "public" || first == "internal" {
            words.removeFirst()
        }
        guard words.first == "import", words.count >= 2 else {
            return nil
        }
        let name = words[1]
        if ["struct", "class", "enum", "func", "var", "let", "typealias", "protocol"].contains(name), words.count >= 3 {
            return words[2].split(separator: ".").first.map(String.init)
        }
        return name.split(separator: ".").first.map(String.init)
    }

    static func swiftFiles(in directory: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    private static func relativePath(_ url: URL, _ root: URL) -> String {
        url.path.replacingOccurrences(of: root.path + "/", with: "")
    }
}

final class PortableCoreImportsTests: XCTestCase {
    func testEveryListedPortableFileExists() {
        for path in PortableCoreManifest.files {
            let url = PortableCoreManifest.sourcesRoot.appendingPathComponent(path)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "\(path) listado mas ausente")
        }
    }

    func testListedPortableFilesDoNotImportPlatformFrameworks() {
        let root = PortableCoreManifest.sourcesRoot
        let violations = PortableCoreManifest.files.flatMap {
            PortableCoreChecker.violations(in: root.appendingPathComponent($0), relativeTo: root)
        }
        XCTAssertEqual(violations, [])
    }

    func testPortableDirectoriesStayFreeOfPlatformFrameworksEvenForUnlistedFiles() {
        let root = PortableCoreManifest.sourcesRoot
        var scanned = 0
        for name in PortableCoreManifest.sweptDirectories {
            let files = PortableCoreChecker.swiftFiles(in: root.appendingPathComponent(name, isDirectory: true))
            scanned += files.count
            XCTAssertEqual(files.flatMap { PortableCoreChecker.violations(in: $0, relativeTo: root) }, [], name)
        }
        XCTAssertGreaterThan(scanned, 20)
    }

    func testListHasNoDuplicates() {
        XCTAssertEqual(Set(PortableCoreManifest.files).count, PortableCoreManifest.files.count)
    }

    func testCheckerFlagsAppKitNetworkAndSwiftUIImports() throws {
        let root = try TempHome.make(for: self)
        let bad = root.appendingPathComponent("Bad.swift")
        try TempHome.write("import Foundation\nimport AppKit\n@preconcurrency import Network\nimport SwiftUI\nlet view = NSView()\n", to: bad)
        let violations = PortableCoreChecker.violations(in: bad, relativeTo: root)
        XCTAssertEqual(violations.count, 4, violations.joined(separator: "\n"))
        XCTAssertTrue(violations.contains("Bad.swift:2: importa AppKit"))
        XCTAssertTrue(violations.contains("Bad.swift:3: importa Network"))
        XCTAssertTrue(violations.contains("Bad.swift:4: importa SwiftUI"))
        XCTAssertTrue(violations.contains("Bad.swift:5: usa NSView"))
    }

    func testCheckerAcceptsFoundationOnly() throws {
        let root = try TempHome.make(for: self)
        let good = root.appendingPathComponent("Good.swift")
        try TempHome.write("import Foundation\nstruct Value {}\n", to: good)
        XCTAssertEqual(PortableCoreChecker.violations(in: good, relativeTo: root), [])
    }

    func testPlatformLayerFilesAreNotListedAsPortable() {
        let platformOnly = [
            "Server/LocalHTTPServer.swift",
            "Integration/NativeTouchBarBridge.swift",
            "Integration/WorkspaceControlling.swift",
            "Core/PreferencesStore.swift",
            "TouchBar/TouchBarStatusView.swift",
            "App/Presentation/FloatingHUDController.swift"
        ]
        for path in platformOnly {
            XCTAssertFalse(PortableCoreManifest.files.contains(path), path)
        }
    }
}
