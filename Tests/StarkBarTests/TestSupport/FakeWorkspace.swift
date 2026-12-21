import Foundation
@testable import StarkBarCore

@MainActor
final class FakeWorkspace: WorkspaceControlling {
    var runningResult: RunningApplicationActivation = .notRunning
    var installedURLs: [String: URL] = [:]
    var openError: Error?
    private(set) var activateCalls: [String] = []
    private(set) var urlLookups: [String] = []
    private(set) var openedURLs: [URL] = []

    var totalCalls: Int {
        activateCalls.count + urlLookups.count + openedURLs.count
    }

    func activateRunningApplication(bundleIdentifier: String) -> RunningApplicationActivation {
        activateCalls.append(bundleIdentifier)
        return runningResult
    }

    func applicationURL(forBundleIdentifier bundleIdentifier: String) -> URL? {
        urlLookups.append(bundleIdentifier)
        return installedURLs[bundleIdentifier]
    }

    func openApplication(at url: URL, completion: @escaping @MainActor (Error?) -> Void) {
        openedURLs.append(url)
        completion(openError)
    }
}
