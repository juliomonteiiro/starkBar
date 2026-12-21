import Foundation
import XCTest
@testable import StarkBarCore

final class LogCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var captured: [String] = []

    var lines: [String] {
        lock.withLock { captured }
    }

    var text: String {
        lines.joined()
    }

    static func install(for testCase: XCTestCase) -> LogCapture {
        let capture = LogCapture()
        Logger.setOutput { line in
            capture.lock.withLock { capture.captured.append(line) }
        }
        testCase.addTeardownBlock {
            Logger.restoreStandardErrorOutput()
        }
        return capture
    }
}
