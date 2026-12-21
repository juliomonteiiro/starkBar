import CoreGraphics
import XCTest

enum GraphicalSession {
    static func require() throws {
        try XCTSkipUnless(CGSessionCopyCurrentDictionary() != nil, "requer sessão gráfica (WindowServer)")
    }
}
