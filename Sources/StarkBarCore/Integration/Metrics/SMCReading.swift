import Foundation
import IOKit

struct SMCValue: Equatable, Sendable {
    var dataType: String
    var bytes: [UInt8]

    init(dataType: String, bytes: [UInt8]) {
        self.dataType = dataType
        self.bytes = bytes
    }
}

protocol SMCReading: Sendable {
    var isAvailable: Bool { get }
    func readKey(_ key: String) -> SMCValue?
}

enum SMCDecoder {
    static func number(_ value: SMCValue) -> Double? {
        let bytes = value.bytes
        let decoded: Double?
        switch value.dataType {
        case "sp78":
            decoded = bytes.count >= 2 ? Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 256 : nil
        case "fpe2":
            decoded = bytes.count >= 2 ? Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4 : nil
        case "flt ":
            if bytes.count >= 4 {
                let bits = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
                decoded = Double(Float(bitPattern: bits))
            } else {
                decoded = nil
            }
        case "ui8 ":
            decoded = bytes.first.map(Double.init)
        case "ui16":
            decoded = bytes.count >= 2 ? Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) : nil
        case "ui32":
            decoded = bytes.count >= 4 ? Double(UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])) : nil
        default:
            decoded = nil
        }
        guard let decoded, decoded.isFinite else {
            return nil
        }
        return decoded
    }
}

final class SystemSMCReader: SMCReading, @unchecked Sendable {
    private enum Layout {
        static let size = 80
        static let selector: UInt32 = 2
        static let key = 0
        static let dataSize = 28
        static let dataType = 32
        static let result = 40
        static let command = 42
        static let bytes = 48
        static let readBytes: UInt8 = 5
        static let readKeyInfo: UInt8 = 9
    }

    private struct KeyInfo {
        var size: UInt32
        var type: UInt32
    }

    private let lock = NSLock()
    private var connection: io_connect_t = 0
    private var keyInfoCache: [UInt32: KeyInfo] = [:]

    var isAvailable: Bool {
        lock.withLock { openIfNeeded() }
    }

    func readKey(_ key: String) -> SMCValue? {
        guard let code = Self.fourCharacterCode(key) else {
            return nil
        }
        return lock.withLock {
            guard openIfNeeded(), let info = keyInfo(for: code), info.size > 0, info.size <= 32 else {
                return nil
            }
            var input = [UInt8](repeating: 0, count: Layout.size)
            Self.store(code, at: Layout.key, in: &input)
            Self.store(info.size, at: Layout.dataSize, in: &input)
            input[Layout.command] = Layout.readBytes
            guard let output = call(input), output[Layout.result] == 0 else {
                return nil
            }
            let bytes = Array(output[Layout.bytes..<(Layout.bytes + Int(info.size))])
            return SMCValue(dataType: Self.string(from: info.type), bytes: bytes)
        }
    }

    deinit {
        if connection != 0 {
            IOServiceClose(connection)
        }
    }

    private func openIfNeeded() -> Bool {
        if connection != 0 {
            return true
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else {
            return false
        }
        defer { IOObjectRelease(service) }
        var opened: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &opened) == KERN_SUCCESS, opened != 0 else {
            return false
        }
        connection = opened
        return true
    }

    private func keyInfo(for code: UInt32) -> KeyInfo? {
        if let cached = keyInfoCache[code] {
            return cached
        }
        var input = [UInt8](repeating: 0, count: Layout.size)
        Self.store(code, at: Layout.key, in: &input)
        input[Layout.command] = Layout.readKeyInfo
        guard let output = call(input), output[Layout.result] == 0 else {
            return nil
        }
        let info = KeyInfo(size: Self.load(from: Layout.dataSize, in: output), type: Self.load(from: Layout.dataType, in: output))
        keyInfoCache[code] = info
        return info
    }

    private func call(_ input: [UInt8]) -> [UInt8]? {
        var output = [UInt8](repeating: 0, count: Layout.size)
        var outputSize = Layout.size
        let status = input.withUnsafeBytes { source in
            output.withUnsafeMutableBytes { destination in
                IOConnectCallStructMethod(connection, Layout.selector, source.baseAddress, Layout.size, destination.baseAddress, &outputSize)
            }
        }
        guard status == KERN_SUCCESS, outputSize == Layout.size else {
            return nil
        }
        return output
    }

    private static func fourCharacterCode(_ key: String) -> UInt32? {
        let scalars = Array(key.utf8)
        guard scalars.count == 4 else {
            return nil
        }
        return scalars.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
    }

    private static func string(from code: UInt32) -> String {
        let bytes = [UInt8(code >> 24 & 0xFF), UInt8(code >> 16 & 0xFF), UInt8(code >> 8 & 0xFF), UInt8(code & 0xFF)]
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func store(_ value: UInt32, at offset: Int, in buffer: inout [UInt8]) {
        buffer.withUnsafeMutableBytes { $0.storeBytes(of: value, toByteOffset: offset, as: UInt32.self) }
    }

    private static func load(from offset: Int, in buffer: [UInt8]) -> UInt32 {
        buffer.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }
}
