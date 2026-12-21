import AppKit
import Foundation

enum PresentationMode: Equatable, Sendable {
    case app
    case appWithControlStrip
    case fullControlStrip
    case functionKeys
    case other(String)
    case notVerified

    init(systemValue: String?) {
        switch systemValue {
        case nil, "":
            self = .notVerified
        case "app":
            self = .app
        case "appWithControlStrip":
            self = .appWithControlStrip
        case "fullControlStrip":
            self = .fullControlStrip
        case "functionKeys":
            self = .functionKeys
        case let value?:
            self = .other(value)
        }
    }

    var displayText: String {
        switch self {
        case .app:
            return "app"
        case .appWithControlStrip:
            return "appWithControlStrip"
        case .fullControlStrip:
            return "fullControlStrip"
        case .functionKeys:
            return "functionKeys"
        case .other(let value):
            return value
        case .notVerified:
            return Strings.Diagnostics.notVerified
        }
    }
}

struct TouchBarAvailabilityReport: Equatable {
    var hardwarePresent: Bool
    var touchBarServerRunning: Bool
    var controlStripRunning: Bool
    var publicAPIAvailable: Bool
    var appIsActive: Bool
    var touchBarVisible: Bool
    var presentationMode: PresentationMode

    var summary: String {
        if !hardwarePresent {
            return Strings.Availability.noHardware
        }
        if !touchBarServerRunning {
            return Strings.Availability.serverNotRunning
        }
        if !publicAPIAvailable {
            return Strings.Availability.publicAPIUnavailable
        }
        if touchBarVisible {
            return Strings.Availability.publicVisible
        }
        if appIsActive {
            return Strings.Availability.waitingForVisibility
        }
        return Strings.Availability.foregroundOnly
    }

    var notes: [String] {
        guard hardwarePresent, touchBarServerRunning else {
            return []
        }
        var result: [String] = []
        if !controlStripRunning {
            result.append(Strings.Availability.controlStripNotRunning)
        }
        switch presentationMode {
        case .appWithControlStrip, .notVerified:
            break
        case .app, .fullControlStrip, .functionKeys, .other:
            result.append(Strings.Availability.presentationModeNote(presentationMode.displayText))
        }
        return result
    }
}

struct TouchBarSystemProbe: Equatable, Sendable {
    var hardwarePresent: Bool
    var touchBarServerRunning: Bool
    var controlStripRunning: Bool
    var publicAPIAvailable: Bool
    var presentationMode: PresentationMode
}

enum TouchBarAvailability {
    static func probeSystem() -> TouchBarSystemProbe {
        TouchBarSystemProbe(
            hardwarePresent: EnvironmentDiagnostic.touchBarHardwarePresent(),
            touchBarServerRunning: EnvironmentDiagnostic.touchBarServerRunning(),
            controlStripRunning: EnvironmentDiagnostic.controlStripRunning(),
            publicAPIAvailable: NSClassFromString("NSTouchBar") != nil,
            presentationMode: currentPresentationMode()
        )
    }

    @MainActor
    static func report(from probe: TouchBarSystemProbe, touchBar: NSTouchBar?) -> TouchBarAvailabilityReport {
        TouchBarAvailabilityReport(
            hardwarePresent: probe.hardwarePresent,
            touchBarServerRunning: probe.touchBarServerRunning,
            controlStripRunning: probe.controlStripRunning,
            publicAPIAvailable: probe.publicAPIAvailable,
            appIsActive: NSApp.isActive,
            touchBarVisible: touchBar?.isVisible ?? false,
            presentationMode: probe.presentationMode
        )
    }

    @MainActor
    static func evaluate(touchBar: NSTouchBar?) async -> TouchBarAvailabilityReport {
        let probe = await Task.detached(priority: .utility) { probeSystem() }.value
        return report(from: probe, touchBar: touchBar)
    }

    static let presentationDomain = "com.apple.touchbar.agent"
    static let presentationModeKey = "PresentationModeGlobal"

    static func currentPresentationMode(
        readDomain: (String) -> [String: Any]? = { UserDefaults.standard.persistentDomain(forName: $0) }
    ) -> PresentationMode {
        PresentationMode(systemValue: readDomain(presentationDomain)?[presentationModeKey] as? String)
    }
}
