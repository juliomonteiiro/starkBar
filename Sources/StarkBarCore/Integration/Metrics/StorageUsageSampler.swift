import Foundation

struct VolumeCapacity: Equatable, Sendable {
    var totalBytes: Int64
    var availableBytes: Int64
}

protocol VolumeCapacityReading: Sendable {
    func primaryVolumeCapacity() -> VolumeCapacity?
}

struct SystemVolumeCapacityReader: VolumeCapacityReading {
    func primaryVolumeCapacity() -> VolumeCapacity? {
        let url = URL(fileURLWithPath: "/", isDirectory: true)
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? url.resourceValues(forKeys: keys), let total = values.volumeTotalCapacity else {
            return nil
        }
        let available = values.volumeAvailableCapacityForImportantUsage ?? values.volumeAvailableCapacity.map(Int64.init)
        guard let available else {
            return nil
        }
        return VolumeCapacity(totalBytes: Int64(total), availableBytes: available)
    }
}

struct StorageUsageSampler: Sendable {
    private let reader: VolumeCapacityReading

    init(reader: VolumeCapacityReading = SystemVolumeCapacityReader()) {
        self.reader = reader
    }

    func sample() -> MetricReading {
        guard let capacity = reader.primaryVolumeCapacity(), capacity.totalBytes > 0, capacity.availableBytes >= 0 else {
            return .unavailable(.storage, .sensorMissing)
        }
        let available = min(capacity.availableBytes, capacity.totalBytes)
        let used = Double(capacity.totalBytes - available)
        return .percent(.storage, fraction: used / Double(capacity.totalBytes))
    }
}
