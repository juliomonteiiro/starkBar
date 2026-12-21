import Darwin
import Foundation

struct PrivateSelectorProbe: Equatable, Sendable {
    var name: String
    var present: Bool
}

struct PrivateAPIProbeResult: Equatable, Sendable {
    var frameworkPath: String
    var frameworkLoadable: Bool
    var loadError: String?
    var appKitSelectors: [PrivateSelectorProbe]

    var requiredSelectorsPresent: Bool {
        let available = Set(appKitSelectors.filter(\.present).map(\.name))
        return PrivateTouchBarSelectors.canPresent(among: available) && PrivateTouchBarSelectors.canDismiss(among: available)
    }
}

enum PrivateAPIAvailability {
    static let frameworkPath = "/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation"

    static func probe() -> PrivateAPIProbeResult {
        guard let handle = dlopen(frameworkPath, RTLD_LAZY) else {
            let error = String(cString: dlerror())
            Logger.error("Falha ao carregar DFRFoundation: \(error)")
            return PrivateAPIProbeResult(
                frameworkPath: frameworkPath,
                frameworkLoadable: false,
                loadError: error,
                appKitSelectors: probeAppKitSelectors()
            )
        }
        dlclose(handle)

        return PrivateAPIProbeResult(
            frameworkPath: frameworkPath,
            frameworkLoadable: true,
            loadError: nil,
            appKitSelectors: probeAppKitSelectors()
        )
    }

    static func probeAppKitSelectors() -> [PrivateSelectorProbe] {
        PrivateTouchBarSelectors.probed.map {
            PrivateSelectorProbe(name: $0, present: PrivateTouchBarSelectors.isImplemented($0))
        }
    }
}
