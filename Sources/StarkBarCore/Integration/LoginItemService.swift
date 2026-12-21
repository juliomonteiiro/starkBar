import Foundation
import ServiceManagement

enum LoginItemStatus: Equatable, Sendable {
    case enabled
    case requiresApproval
    case disabled
    case unavailable
}

enum LoginItemError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return Strings.Advanced.loginUnavailableError
        }
    }
}

@MainActor
protocol LoginItemControlling: AnyObject {
    var status: LoginItemStatus { get }
    func setEnabled(_ enabled: Bool) throws
    func openSystemSettings()
}

@MainActor
final class LoginItemService: LoginItemControlling {
    private static let bundleExtension = "app"

    private let service: SMAppService
    private let bundleURL: URL

    init(service: SMAppService = .mainApp, bundleURL: URL = Bundle.main.bundleURL) {
        self.service = service
        self.bundleURL = bundleURL
    }

    var status: LoginItemStatus {
        guard bundleURL.pathExtension == Self.bundleExtension else {
            return .unavailable
        }
        switch service.status {
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        case .notRegistered:
            return .disabled
        case .notFound:
            return .unavailable
        @unknown default:
            return .unavailable
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        let current = status
        guard current != .unavailable else {
            throw LoginItemError.unavailable
        }
        if enabled {
            switch current {
            case .enabled, .unavailable:
                return
            case .requiresApproval:
                openSystemSettings()
            case .disabled:
                try service.register()
            }
        } else {
            switch current {
            case .enabled, .requiresApproval:
                try service.unregister()
            case .disabled, .unavailable:
                return
            }
        }
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
