import AppKit
import XCTest

@MainActor
enum RenderHelpers {
    typealias Average = (red: CGFloat, green: CGFloat, blue: CGFloat)

    static func bitmap(of view: NSView) throws -> NSBitmapImageRep {
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    static func averageColor(_ rep: NSBitmapImageRep) -> Average {
        var total: Average = (0, 0, 0)
        var count: CGFloat = 0
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                total.red += color.redComponent
                total.green += color.greenComponent
                total.blue += color.blueComponent
                count += 1
            }
        }
        guard count > 0 else {
            return (0, 0, 0)
        }
        return (total.red / count, total.green / count, total.blue / count)
    }

    static func hasVisibleContrast(_ rep: NSBitmapImageRep, minimumSpread: CGFloat = 0.1) -> Bool {
        var minimum: CGFloat = 1
        var maximum: CGFloat = 0
        let step = max(rep.pixelsWide / 60, 1)
        for x in stride(from: 0, to: rep.pixelsWide, by: step) {
            for y in stride(from: 0, to: rep.pixelsHigh, by: step) {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let luminance = (color.redComponent + color.greenComponent + color.blueComponent) / 3
                minimum = min(minimum, luminance)
                maximum = max(maximum, luminance)
            }
        }
        return maximum - minimum > minimumSpread
    }

    static func distance(_ lhs: NSColor, _ rhs: NSColor) -> CGFloat {
        abs(lhs.redComponent - rhs.redComponent) + abs(lhs.greenComponent - rhs.greenComponent) + abs(lhs.blueComponent - rhs.blueComponent)
    }

    static func png(of rep: NSBitmapImageRep) throws -> Data {
        try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    }
}

extension NSView {
    var allDescendants: [NSView] {
        subviews + subviews.flatMap(\.allDescendants)
    }

    func descendants<T: NSView>(of type: T.Type) -> [T] {
        allDescendants.compactMap { $0 as? T }
    }

    func switchControl(labeled label: String) -> NSSwitch? {
        descendants(of: NSSwitch.self).first { $0.accessibilityLabel() == label }
    }

    func button(titled title: String) -> NSButton? {
        descendants(of: NSButton.self).first { $0.title == title }
    }
}
