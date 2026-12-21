import AppKit
import UniformTypeIdentifiers

struct ApplicationReference: Equatable {
    var bundleIdentifier: String
    var name: String
    var url: URL?

    static func read(from url: URL) -> ApplicationReference? {
        guard url.pathExtension.lowercased() == "app", let bundle = Bundle(url: url),
              let identifier = bundle.bundleIdentifier, TapPreferences.isValid(bundleIdentifier: identifier) else {
            return nil
        }
        let info = bundle.infoDictionary ?? [:]
        let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        return ApplicationReference(bundleIdentifier: identifier, name: name, url: url)
    }
}

@MainActor
protocol PreferencesPanels: AnyObject {
    func chooseApplication() -> URL?
    func chooseExportDestination(suggestedName: String) -> URL?
    func chooseImportSource() -> URL?
    func inform(title: String, message: String)
    func application(forBundleIdentifier bundleIdentifier: String) -> ApplicationReference?
}

@MainActor
final class SystemPreferencesPanels: PreferencesPanels {
    func chooseApplication() -> URL? {
        let panel = NSOpenPanel()
        panel.title = Strings.Touch.chooseAppPanelTitle
        panel.prompt = Strings.Touch.chooseAppPanelPrompt
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        return panel.runModal() == .OK ? panel.url : nil
    }

    func chooseExportDestination(suggestedName: String) -> URL? {
        let panel = NSSavePanel()
        panel.title = Strings.Advanced.exportPanelTitle
        panel.prompt = Strings.Advanced.exportPanelPrompt
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    func chooseImportSource() -> URL? {
        let panel = NSOpenPanel()
        panel.title = Strings.Advanced.importPanelTitle
        panel.prompt = Strings.Advanced.importPanelPrompt
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    func inform(title: String, message: String) {
        AlertPresenter.inform(title: title, message: message)
    }

    func application(forBundleIdentifier bundleIdentifier: String) -> ApplicationReference? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        return ApplicationReference.read(from: url)
    }
}
