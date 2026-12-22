import Foundation

struct MetricsRuntimeStatus: Equatable, Sendable {
    var isRunning = false
    var sampleCount = 0
    var averageSampleCost: TimeInterval = 0
    var visibleSurfaces: Set<String> = []
    var unavailable: [UnavailableMetricSummary] = []

    var presentedSurfaces: [String] {
        StatsSurfaceID.all.filter { visibleSurfaces.contains($0) && $0 != StatsSurfaceID.preferencesPreview }
    }

    var orderedSurfaces: [String] {
        StatsSurfaceID.all.filter { visibleSurfaces.contains($0) }
    }
}

@MainActor
final class MetricsObservation {
    private var cancelAction: (@MainActor () -> Void)?

    init(cancel: @escaping @MainActor () -> Void) {
        cancelAction = cancel
    }

    var isActive: Bool {
        cancelAction != nil
    }

    func cancel() {
        let action = cancelAction
        cancelAction = nil
        action?()
    }
}
