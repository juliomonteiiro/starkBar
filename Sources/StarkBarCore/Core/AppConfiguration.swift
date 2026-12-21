import Foundation

public struct AppConfiguration: Equatable, Sendable {
    public static let defaultServerPort: UInt16 = StarkBarPreferences.Defaults.serverPort

    public var printDiagnosticsAndExit: Bool
    public var runGlobalPresentationProbe: Bool
    public var installHooks: Bool
    public var uninstallHooks: Bool
    public var previewHooks: Bool
    var showPreferences = false
    var showOnboarding = false
    var preferencesPaneName: String?
    var forcedAppearanceName: String?
    var homeDirectoryOverride: URL?

    public init(
        printDiagnosticsAndExit: Bool,
        runGlobalPresentationProbe: Bool,
        installHooks: Bool = false,
        uninstallHooks: Bool = false,
        previewHooks: Bool = false
    ) {
        self.printDiagnosticsAndExit = printDiagnosticsAndExit
        self.runGlobalPresentationProbe = runGlobalPresentationProbe
        self.installHooks = installHooks
        self.uninstallHooks = uninstallHooks
        self.previewHooks = previewHooks
    }

    public static let homeEnvironmentVariable = "STARKBAR_HOME"

    public static func parse(
        arguments: [String],
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> AppConfiguration {
        var configuration = AppConfiguration(
            printDiagnosticsAndExit: arguments.contains("--diagnose"),
            runGlobalPresentationProbe: arguments.contains("--probe-global-touchbar"),
            installHooks: arguments.contains("--install-hooks"),
            uninstallHooks: arguments.contains("--uninstall-hooks"),
            previewHooks: arguments.contains("--preview-hooks")
        )
        configuration.showPreferences = arguments.contains("--show-preferences")
        configuration.showOnboarding = arguments.contains("--show-onboarding")
        configuration.preferencesPaneName = value(of: "--preferences-pane", in: arguments)
        configuration.forcedAppearanceName = value(of: "--appearance", in: arguments)
        configuration.homeDirectoryOverride = homeOverride(from: environment)
        return configuration
    }

    static func homeOverride(from environment: [String: String]) -> URL? {
        guard let raw = environment[homeEnvironmentVariable], raw.hasPrefix("/") else {
            return nil
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: raw, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }
        return URL(fileURLWithPath: raw, isDirectory: true).standardizedFileURL
    }

    private static func value(of flag: String, in arguments: [String]) -> String? {
        let prefix = flag + "="
        return arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }

    var hookCommandRequested: Bool {
        previewHooks || installHooks || uninstallHooks
    }
}
