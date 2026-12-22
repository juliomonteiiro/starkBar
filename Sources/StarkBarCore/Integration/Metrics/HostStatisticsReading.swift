import Darwin
import Foundation

struct CPUCoreTicks: Equatable, Sendable {
    var user: UInt32
    var system: UInt32
    var idle: UInt32
    var nice: UInt32

    init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32 = 0) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

struct MemoryStatistics: Equatable, Sendable {
    var pageSize: UInt64
    var internalPages: UInt64
    var purgeablePages: UInt64
    var wiredPages: UInt64
    var compressedPages: UInt64

    var usedBytes: UInt64 {
        let appPages = internalPages > purgeablePages ? internalPages - purgeablePages : 0
        return (appPages + wiredPages + compressedPages) &* pageSize
    }
}

protocol HostStatisticsReading: Sendable {
    func cpuTicks() -> [CPUCoreTicks]?
    func memoryStatistics() -> MemoryStatistics?
    func physicalMemoryBytes() -> UInt64?
    func memoryPressureLevel() -> Int?
}

enum SysctlReader {
    static func uint64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else {
            return nil
        }
        return value
    }

    static func int32(_ name: String) -> Int32? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else {
            return nil
        }
        return value
    }
}

enum HardwareTraits {
    static let isAppleSilicon: Bool = {
        if SysctlReader.int32("hw.optional.arm64") == 1 {
            return true
        }
        return SysctlReader.int32("sysctl.proc_translated") == 1
    }()
}

enum MonotonicTime {
    static func now() -> TimeInterval {
        TimeInterval(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
    }
}

struct SystemHostStatisticsReader: HostStatisticsReading {
    private static let hostPort: mach_port_t = mach_host_self()

    func cpuTicks() -> [CPUCoreTicks]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(Self.hostPort, PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else {
            return nil
        }
        defer {
            let address = vm_address_t(UInt(bitPattern: info))
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, address, size)
        }
        let stride = Int(CPU_STATE_MAX)
        guard cpuCount > 0, Int(infoCount) >= Int(cpuCount) * stride else {
            return nil
        }
        return (0..<Int(cpuCount)).map { index in
            let base = index * stride
            return CPUCoreTicks(
                user: UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                system: UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                idle: UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]),
                nice: UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            )
        }
    }

    func memoryStatistics() -> MemoryStatistics? {
        var statistics = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(Self.hostPort, HOST_VM_INFO64, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return nil
        }
        var pageSize: vm_size_t = 0
        guard host_page_size(Self.hostPort, &pageSize) == KERN_SUCCESS, pageSize > 0 else {
            return nil
        }
        return MemoryStatistics(
            pageSize: UInt64(pageSize),
            internalPages: UInt64(statistics.internal_page_count),
            purgeablePages: UInt64(statistics.purgeable_count),
            wiredPages: UInt64(statistics.wire_count),
            compressedPages: UInt64(statistics.compressor_page_count)
        )
    }

    func physicalMemoryBytes() -> UInt64? {
        SysctlReader.uint64("hw.memsize")
    }

    func memoryPressureLevel() -> Int? {
        SysctlReader.int32("kern.memorystatus_vm_pressure_level").map(Int.init)
    }
}
