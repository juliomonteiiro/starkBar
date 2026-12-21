import Foundation
@testable import StarkBarCore

@MainActor
final class FakePreferencesPanels: PreferencesPanels {
    var applicationURL: URL?
    var exportURL: URL?
    var importURL: URL?
    var installedApplications: [String: ApplicationReference] = [:]
    private(set) var informed: [(title: String, message: String)] = []
    private(set) var applicationPanelOpened = 0

    func chooseApplication() -> URL? {
        applicationPanelOpened += 1
        return applicationURL
    }

    func chooseExportDestination(suggestedName: String) -> URL? {
        exportURL
    }

    func chooseImportSource() -> URL? {
        importURL
    }

    func inform(title: String, message: String) {
        informed.append((title, message))
    }

    func application(forBundleIdentifier bundleIdentifier: String) -> ApplicationReference? {
        installedApplications[bundleIdentifier]
    }
}
