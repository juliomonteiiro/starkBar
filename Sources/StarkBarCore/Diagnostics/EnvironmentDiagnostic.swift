import Darwin
import Foundation

struct EnvironmentSnapshot: Equatable, Sendable {
    var architecture: String
    var modelIdentifier: String
    var processorName: String
    var memoryBytes: UInt64
    var macOSVersion: String
    var macOSBuild: String
    var sipEnabled: Bool?
    var processIdentifiers: [String: Int32]
}

enum EnvironmentDiagnostic {
    static let processTimeout: TimeInterval = 3

    static func capture() -> EnvironmentSnapshot {
        EnvironmentSnapshot(
            architecture: machineArchitecture(),
            modelIdentifier: sysctlString("hw.model") ?? "unknown",
            processorName: sysctlString("machdep.cpu.brand_string") ?? "unknown",
            memoryBytes: sysctlUInt64("hw.memsize") ?? ProcessInfo.processInfo.physicalMemory,
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            macOSBuild: sysctlString("kern.osversion") ?? "unknown",
            sipEnabled: readSIPStatus(),
            processIdentifiers: runningTouchBarProcesses()
        )
    }

    static func machineArchitecture() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafePointer(to: &systemInfo.machine) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { cString in
                String(cString: cString)
            }
        }
    }

    static func touchBarHardwarePresent() -> Bool {
        let output = run("/usr/sbin/ioreg", arguments: ["-r", "-n", "Touch Bar Display", "-d", "1"])
        return output?.contains("Touch Bar Display") ?? false
    }

    static func touchBarServerRunning() -> Bool {
        processPID(named: "TouchBarServer") != nil
    }

    static func controlStripRunning() -> Bool {
        processPID(named: "ControlStrip") != nil
    }

    static func processPID(named processName: String) -> Int32? {
        guard let output = run("/usr/bin/pgrep", arguments: ["-x", processName]) else {
            return nil
        }
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return Int32(trimmed.split(separator: "\n").first ?? "")
    }

    private static func runningTouchBarProcesses() -> [String: Int32] {
        var result: [String: Int32] = [:]
        for name in ["TouchBarServer", "ControlStrip"] {
            if let pid = processPID(named: name) {
                result[name] = pid
            }
        }
        return result
    }

    private static func readSIPStatus() -> Bool? {
        guard let output = run("/usr/bin/csrutil", arguments: ["status"])?.lowercased() else {
            return nil
        }
        if output.contains("enabled") {
            return true
        }
        if output.contains("disabled") {
            return false
        }
        return nil
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }

        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else {
            return nil
        }
        let data = Data(buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) })
        return String(decoding: data, as: UTF8.self)
    }

    private static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else {
            return nil
        }
        return value
    }

    static func run(_ launchPath: String, arguments: [String], timeout: TimeInterval = processTimeout) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments

        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            finished.signal()
        }

        do {
            try process.run()
        } catch {
            Logger.error("Falha ao executar \(launchPath): \(error.localizedDescription)")
            return nil
        }

        let reader = PipeReader(handle: stdout.fileHandleForReading)
        guard finished.wait(timeout: .now() + timeout) == .success else {
            process.terminate()
            Logger.warning("\(launchPath) não terminou em \(timeout) s e foi encerrado.")
            return nil
        }
        return reader.waitForOutput(timeout: timeout).map { String(decoding: $0, as: UTF8.self) }
    }
}

private final class PipeReader: @unchecked Sendable {
    private let lock = NSLock()
    private let done = DispatchSemaphore(value: 0)
    private var data: Data?

    init(handle: FileHandle) {
        DispatchQueue.global(qos: .utility).async { [self] in
            let output = handle.readDataToEndOfFile()
            lock.withLock { data = output }
            done.signal()
        }
    }

    func waitForOutput(timeout: TimeInterval) -> Data? {
        guard done.wait(timeout: .now() + timeout) == .success else {
            return nil
        }
        return lock.withLock { data }
    }
}
