import Darwin
import Foundation

struct NetworkInterfaceCounters: Equatable, Sendable {
    var name: String
    var isUp: Bool
    var isLoopback: Bool
    var inputBytes: UInt64
    var outputBytes: UInt64

    init(name: String, isUp: Bool = true, isLoopback: Bool = false, inputBytes: UInt64, outputBytes: UInt64) {
        self.name = name
        self.isUp = isUp
        self.isLoopback = isLoopback
        self.inputBytes = inputBytes
        self.outputBytes = outputBytes
    }
}

protocol NetworkCountersReading: Sendable {
    func interfaceCounters() -> [NetworkInterfaceCounters]?
}

struct SystemNetworkCountersReader: NetworkCountersReading {
    func interfaceCounters() -> [NetworkInterfaceCounters]? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else {
            return nil
        }
        defer { freeifaddrs(head) }
        var result: [NetworkInterfaceCounters] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard let address = entry.pointee.ifa_addr, Int32(address.pointee.sa_family) == AF_LINK,
                  let data = entry.pointee.ifa_data else {
                continue
            }
            let flags = Int32(entry.pointee.ifa_flags)
            let counters = data.assumingMemoryBound(to: if_data.self).pointee
            result.append(
                NetworkInterfaceCounters(
                    name: String(cString: entry.pointee.ifa_name),
                    isUp: flags & IFF_UP != 0 && flags & IFF_RUNNING != 0,
                    isLoopback: flags & IFF_LOOPBACK != 0,
                    inputBytes: UInt64(counters.ifi_ibytes),
                    outputBytes: UInt64(counters.ifi_obytes)
                )
            )
        }
        return result
    }
}

final class NetworkRateSampler: @unchecked Sendable {
    static let staleBaselineSeconds: TimeInterval = 30
    static let excludedPrefixes = ["lo", "utun", "gif", "stf", "bridge", "awdl", "llw", "ap", "anpi", "vmenet", "vnic"]

    private struct Totals {
        var input: UInt64
        var output: UInt64
    }

    private let reader: NetworkCountersReading
    private let clock: @Sendable () -> TimeInterval
    private let lock = NSLock()
    private var previous: [String: Totals]?
    private var previousTime: TimeInterval?

    init(reader: NetworkCountersReading = SystemNetworkCountersReader(), clock: @escaping @Sendable () -> TimeInterval = MonotonicTime.now) {
        self.reader = reader
        self.clock = clock
    }

    static func countsTraffic(_ interface: NetworkInterfaceCounters) -> Bool {
        guard interface.isUp, !interface.isLoopback else {
            return false
        }
        return !excludedPrefixes.contains { interface.name.hasPrefix($0) }
    }

    func sample() -> MetricReading {
        guard let interfaces = reader.interfaceCounters() else {
            return .unavailable(.network, .sensorMissing)
        }
        var current: [String: Totals] = [:]
        for interface in interfaces where Self.countsTraffic(interface) {
            current[interface.name] = Totals(input: interface.inputBytes, output: interface.outputBytes)
        }
        let now = clock()
        return lock.withLock {
            defer {
                previous = current
                previousTime = now
            }
            guard let base = previous, let baseTime = previousTime, now > baseTime, now - baseTime <= Self.staleBaselineSeconds else {
                return .unavailable(.network, .notYetSampled)
            }
            var download: UInt64 = 0
            var upload: UInt64 = 0
            for (name, totals) in current {
                guard let old = base[name] else {
                    continue
                }
                download += Self.delta(from: old.input, to: totals.input)
                upload += Self.delta(from: old.output, to: totals.output)
            }
            let elapsed = now - baseTime
            return .network(downloadBytesPerSecond: Double(download) / elapsed, uploadBytesPerSecond: Double(upload) / elapsed)
        }
    }

    static func delta(from old: UInt64, to new: UInt64) -> UInt64 {
        if new >= old {
            return new - old
        }
        if old <= UInt64(UInt32.max) {
            return new + (UInt64(UInt32.max) + 1) - old
        }
        return 0
    }
}
