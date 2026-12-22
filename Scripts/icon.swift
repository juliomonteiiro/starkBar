import AppKit
import CoreGraphics
import Foundation

enum Palette {
    static let cyan = CGColor(red: 0.38, green: 0.86, blue: 1.0, alpha: 1)
    static let ice = CGColor(red: 0.80, green: 0.96, blue: 1.0, alpha: 1)
    static let deep = CGColor(red: 0.08, green: 0.45, blue: 0.78, alpha: 1)
    static let agents: [CGColor] = [
        CGColor(red: 1.00, green: 0.74, blue: 0.22, alpha: 1),
        CGColor(red: 0.28, green: 0.68, blue: 1.00, alpha: 1),
        CGColor(red: 0.96, green: 0.38, blue: 0.78, alpha: 1),
        CGColor(red: 0.22, green: 0.92, blue: 0.62, alpha: 1),
        CGColor(red: 1.00, green: 0.32, blue: 0.32, alpha: 1)
    ]
}

func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations)!
}

func point(_ center: CGPoint, _ radius: CGFloat, _ angle: CGFloat) -> CGPoint {
    CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
}

func arc(_ context: CGContext, _ center: CGPoint, radius: CGFloat, width: CGFloat, color: CGColor, from: CGFloat = 0, to: CGFloat = .pi * 2, glow: CGFloat = 0) {
    context.saveGState()
    if glow > 0 {
        context.setShadow(offset: .zero, blur: glow, color: color.copy(alpha: 0.95))
    }
    context.setStrokeColor(color)
    context.setLineWidth(width)
    context.setLineCap(.round)
    context.addArc(center: center, radius: radius, startAngle: from, endAngle: to, clockwise: false)
    context.strokePath()
    context.restoreGState()
}

func ticks(_ context: CGContext, _ center: CGPoint, inner: CGFloat, count: Int) {
    for index in 0..<count {
        let angle = CGFloat(index) / CGFloat(count) * .pi * 2
        let major = index % 6 == 0
        let length: CGFloat = major ? 30 : 15
        context.setStrokeColor(Palette.cyan.copy(alpha: major ? 0.75 : 0.38)!)
        context.setLineWidth(major ? 5 : 3)
        context.setLineCap(.round)
        context.move(to: point(center, inner, angle))
        context.addLine(to: point(center, inner + length, angle))
        context.strokePath()
    }
}

func orb(_ context: CGContext, at center: CGPoint, radius: CGFloat, color: CGColor) {
    context.saveGState()
    context.setShadow(offset: .zero, blur: 46, color: color)
    context.setFillColor(color)
    context.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.clip()
    let shade = gradient(
        [CGColor(red: 1, green: 1, blue: 1, alpha: 0.95), color, color.copy(alpha: 1)!, CGColor(red: 0, green: 0, blue: 0, alpha: 0.35)],
        [0, 0.3, 0.7, 1]
    )
    context.drawRadialGradient(
        shade,
        startCenter: CGPoint(x: center.x - radius * 0.3, y: center.y + radius * 0.35), startRadius: 0,
        endCenter: center, endRadius: radius * 1.15, options: []
    )
    context.restoreGState()

    context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.55))
    context.setLineWidth(3)
    context.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.strokePath()
}

func renderMaster(side: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)

    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let radius = tile.width * 0.2237
    let tilePath = CGPath(roundedRect: tile, cornerWidth: radius, cornerHeight: radius, transform: nil)
    let center = CGPoint(x: 512, y: 512)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -16), blur: 38, color: CGColor(gray: 0, alpha: 0.55))
    context.addPath(tilePath)
    context.setFillColor(CGColor(red: 0.02, green: 0.04, blue: 0.08, alpha: 1))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tilePath)
    context.clip()

    context.drawLinearGradient(
        gradient(
            [
                CGColor(red: 0.09, green: 0.15, blue: 0.27, alpha: 1),
                CGColor(red: 0.03, green: 0.06, blue: 0.12, alpha: 1),
                CGColor(red: 0.01, green: 0.02, blue: 0.05, alpha: 1)
            ],
            [0, 0.5, 1]
        ),
        start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: []
    )

    context.drawRadialGradient(
        gradient([Palette.cyan.copy(alpha: 0.34)!, Palette.deep.copy(alpha: 0.12)!, Palette.deep.copy(alpha: 0)!], [0, 0.5, 1]),
        startCenter: center, startRadius: 0, endCenter: center, endRadius: 400, options: []
    )

    ticks(context, center, inner: 268, count: 90)

    arc(context, center, radius: 252, width: 4, color: Palette.cyan.copy(alpha: 0.55)!)

    let orbRadius: CGFloat = 36
    let orbitRadius: CGFloat = 322
    arc(context, center, radius: orbitRadius, width: 3, color: Palette.cyan.copy(alpha: 0.3)!)
    for (index, color) in Palette.agents.enumerated() {
        let angle = .pi / 2 - CGFloat(index) * .pi * 2 / 5
        let spoke = point(center, 262, angle)
        let tip = point(center, orbitRadius - orbRadius, angle)
        context.setStrokeColor(color.copy(alpha: 0.7)!)
        context.setLineWidth(5)
        context.setLineCap(.round)
        context.move(to: spoke)
        context.addLine(to: tip)
        context.strokePath()
        orb(context, at: point(center, orbitRadius, angle), radius: orbRadius, color: color)
    }

    let gap: CGFloat = 0.22
    for index in 0..<3 {
        let start = CGFloat(index) * .pi * 2 / 3 + gap + .pi / 6
        let end = CGFloat(index + 1) * .pi * 2 / 3 - gap + .pi / 6
        arc(context, center, radius: 200, width: 22, color: Palette.cyan, from: start, to: end, glow: 34)
    }
    arc(context, center, radius: 158, width: 5, color: Palette.ice.copy(alpha: 0.7)!, glow: 12)

    let triangle = CGMutablePath()
    for index in 0..<3 {
        let corner = point(center, 112, .pi / 2 + CGFloat(index) * .pi * 2 / 3 + .pi)
        index == 0 ? triangle.move(to: corner) : triangle.addLine(to: corner)
    }
    triangle.closeSubpath()
    context.saveGState()
    context.setShadow(offset: .zero, blur: 26, color: Palette.cyan)
    context.setStrokeColor(Palette.ice)
    context.setLineWidth(9)
    context.setLineJoin(.round)
    context.addPath(triangle)
    context.strokePath()
    context.restoreGState()

    context.saveGState()
    context.setShadow(offset: .zero, blur: 50, color: Palette.cyan)
    context.drawRadialGradient(
        gradient(
            [CGColor(red: 1, green: 1, blue: 1, alpha: 1), Palette.ice, Palette.cyan.copy(alpha: 0)!],
            [0, 0.4, 1]
        ),
        startCenter: center, startRadius: 0, endCenter: center, endRadius: 78, options: []
    )
    context.restoreGState()

    let sheen = CGRect(x: 100, y: 512, width: 824, height: 412)
    context.addPath(CGPath(ellipseIn: CGRect(x: sheen.minX - 120, y: sheen.midY + 150, width: sheen.width + 240, height: 620), transform: nil))
    context.clip()
    context.drawLinearGradient(
        gradient([CGColor(red: 1, green: 1, blue: 1, alpha: 0.08), CGColor(red: 1, green: 1, blue: 1, alpha: 0)], [0, 1]),
        start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 660), options: []
    )
    context.restoreGState()

    context.saveGState()
    context.setLineWidth(5)
    context.addPath(tilePath)
    context.replacePathWithStrokedPath()
    context.clip()
    context.drawLinearGradient(
        gradient([CGColor(red: 1, green: 1, blue: 1, alpha: 0.38), CGColor(red: 1, green: 1, blue: 1, alpha: 0.04)], [0, 1]),
        start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: []
    )
    context.restoreGState()

    return context.makeImage()!
}

func scaled(_ image: CGImage, to side: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    return context.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let representation = NSBitmapImageRep(cgImage: image)
    guard let data = representation.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: url)
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("uso: icon.swift <pasta.iconset>\n".utf8))
    exit(2)
}

let iconset = URL(fileURLWithPath: arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
let master = renderMaster(side: 1024)
let variants: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]
for (name, side) in variants {
    try writePNG(side == 1024 ? master : scaled(master, to: side), to: iconset.appendingPathComponent(name))
}
