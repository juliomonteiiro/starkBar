import Darwin
import Foundation

@MainActor
final class SystemCloseBoxControl {
    private static let symbolName = "DFRSystemModalShowsCloseBoxWhenFrontMost"
    private static let x86EmptyPrologue: [UInt8] = [0x55, 0x48, 0x89, 0xE5, 0x5D, 0xC3]
    private static let x86ReturnOnly: [UInt8] = [0xC3]
    private static let armReturn: [UInt8] = [0xC0, 0x03, 0x5F, 0xD6]

    private let symbol: UnsafeMutableRawPointer?

    init(frameworkPath: String = PrivateAPIAvailability.frameworkPath) {
        if let handle = dlopen(frameworkPath, RTLD_LAZY) {
            symbol = dlsym(handle, Self.symbolName)
        } else {
            symbol = nil
        }
    }

    var isResolved: Bool {
        symbol != nil
    }

    var isNoOp: Bool {
        guard let symbol else {
            return false
        }
        let bytes = symbol.assumingMemoryBound(to: UInt8.self)
        let candidates = [Self.x86EmptyPrologue, Self.x86ReturnOnly, Self.armReturn]
        return candidates.contains { pattern in
            pattern.indices.allSatisfy { bytes[$0] == pattern[$0] }
        }
    }
}
