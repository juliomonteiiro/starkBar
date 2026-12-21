import AppKit
import Foundation

enum RunningApplicationActivation: Equatable, Sendable {
    case notRunning
    case activated
    case failed
}

@MainActor
protocol WorkspaceControlling: AnyObject {
    func activateRunningApplication(bundleIdentifier: String) -> RunningApplicationActivation
    func applicationURL(forBundleIdentifier bundleIdentifier: String) -> URL?
    func openApplication(at url: URL, completion: @escaping @MainActor (Error?) -> Void)
}

@MainActor
final class SystemWorkspace: WorkspaceControlling {
    func activateRunningApplication(bundleIdentifier: String) -> RunningApplicationActivation {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first { !$0.isTerminated }
        guard let running else {
            return .notRunning
        }
        let activated: Bool
        if #available(macOS 14.0, *) {
            activated = running.activate(from: NSRunningApplication.current, options: [.activateAllWindows])
        } else {
            activated = running.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        }
        return activated ? .activated : .failed
    }

    func applicationURL(forBundleIdentifier bundleIdentifier: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
    }

    func openApplication(at url: URL, completion: @escaping @MainActor (Error?) -> Void) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            Task { @MainActor in
                completion(error)
            }
        }
    }
}
