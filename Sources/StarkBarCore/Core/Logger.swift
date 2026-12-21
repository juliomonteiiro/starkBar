import Foundation

enum LogLevel: String, Comparable, CaseIterable, Codable, Sendable {
    case info
    case warning
    case error

    private var rank: Int {
        switch self {
        case .info:
            return 0
        case .warning:
            return 1
        case .error:
            return 2
        }
    }

    static func < (lhs: LogLevel, rhs: LogLevel) -> Bool {
        lhs.rank < rhs.rank
    }
}

enum Logger {
    static let levelEnvironmentVariable = "STARKBAR_LOG_LEVEL"

    private final class Sink: @unchecked Sendable {
        private let lock = NSLock()
        private let formatter = ISO8601DateFormatter()
        private var minimumLevel: LogLevel
        private var output: @Sendable (String) -> Void = Logger.writeToStandardError

        init(minimumLevel: LogLevel) {
            self.minimumLevel = minimumLevel
        }

        func setOutput(_ newOutput: @escaping @Sendable (String) -> Void) {
            lock.withLock { output = newOutput }
        }

        func setMinimumLevel(_ level: LogLevel) {
            lock.withLock { minimumLevel = level }
        }

        func currentMinimumLevel() -> LogLevel {
            lock.withLock { minimumLevel }
        }

        func write(_ level: LogLevel, _ message: String) {
            lock.withLock {
                guard Logger.isEnabled(level, minimum: minimumLevel) else {
                    return
                }
                let line = "[\(formatter.string(from: Date()))] [\(level.rawValue.uppercased())] \(message)\n"
                output(line)
            }
        }
    }

    private static let sink = Sink(minimumLevel: level(fromEnvironment: ProcessInfo.processInfo.environment))

    static func setOutput(_ output: @escaping @Sendable (String) -> Void) {
        sink.setOutput(output)
    }

    static func restoreStandardErrorOutput() {
        sink.setOutput(writeToStandardError)
    }

    private static func writeToStandardError(_ line: String) {
        try? FileHandle.standardError.write(contentsOf: Data(line.utf8))
    }

    static var minimumLevel: LogLevel {
        get { sink.currentMinimumLevel() }
        set { sink.setMinimumLevel(newValue) }
    }

    static func isEnabled(_ level: LogLevel, minimum: LogLevel) -> Bool {
        level >= minimum
    }

    static func level(fromEnvironment environment: [String: String]) -> LogLevel {
        environment[levelEnvironmentVariable].flatMap { LogLevel(rawValue: $0.lowercased()) } ?? .info
    }

    static func info(_ message: String) {
        sink.write(.info, message)
    }

    static func warning(_ message: String) {
        sink.write(.warning, message)
    }

    static func error(_ message: String) {
        sink.write(.error, message)
    }
}
