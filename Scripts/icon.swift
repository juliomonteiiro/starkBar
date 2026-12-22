import AppKit
import CoreGraphics
import Foundation

struct Palette {
    static let cyan = CGColor(red: 0.35, green: 0.84, blue: 1.0, alpha: 1)
    static let deepCyan = CGColor(red: 0.10, green: 0.50, blue: 0.80, alpha: 1)
    static let agents: [CGColor] = [
        CGColor(red: 1.00, green: 0.72, blue: 0.20, alpha: 1),
        CGColor(red: 0.25, green: 0.65, blue: 1.00, alpha: 1),
        CGColor(red: 0.95, green: 0.35, blue: 0.75, alpha: 1),
        CGColor(red: 0.20, green: 0.90, blue: 0.60, alpha: 1),
        CGColor(red: 1.00, green: 0.30, blue: 0.30, alpha: 1)
    ]
}

func squircle(in rect: CGRect) -> CGPath {
    let radius = rect.width * 0.2237
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func gradient(_ colors: [CGColor], locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations)!
}

func drawRing(_ context: CGContext, center: CGPoint, radius: CGFloat, width: CGFloat, color: CGColor, glow: CGFloat, dash: [CGFloat] = []) {
    context.saveGState()
    context.setShadow(offset: .zero, blur: glow, color: color.copy(alpha: 0.9))
    context.setStrokeColor(color)
    context.setLineWidth(width)
    context.setLineCap(.round)
    context.setLineDash(phase: 0, lengths: dash)
    context.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.strokePath()
    context.restoreGState()
}

func drawArc(_ context: CGContext, center: CGPoint, radius: CGFloat, width: CGFloat, color: CGColor, start: CGFloat, end: CGFloat, glow: CGFloat) {
    context.saveGState()
    context.setShadow(offset: .zero, blur: glow, color: color.copy(alpha: 0.9))
    context.setStrokeColor(color)
    context.setLineWidth(width)
    context.setLineCap(.round)
    context.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
    context.strokePath()
    context.restoreGState()
}

func renderMaster(side: Int) -> CGImage {
    let size = CGFloat(side)
    let space = CGColorSpaceCreateDeviceRGB()
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.scaleBy(x: size / 1024, y: size / 1024)

    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = squircle(in: tile)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 34, color: CGColor(gray: 0, alpha: 0.5))
    context.addPath(tilePath)
    context.setFillColor(CGColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 1))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    let background = gradient(
        [
            CGColor(red: 0.10, green: 0.17, blue: 0.30, alpha: 1),
            CGColor(red: 0.04, green: 0.07, blue: 0.13, alpha: 1),
            CGColor(red: 0.01, green: 0.02, blue: 0.04, alpha: 1)
        ],
        locations: [0, 0.55, 1]
    )
    context.drawRadialGradient(
        background,
        startCenter: CGPoint(x: 512, y: 680), startRadius: 0,
        endCenter: CGPoint(x: 512, y: 560), endRadius: 620,
        options: [.drawsAfterEndLocation]
    )

    let center = CGPoint(x: 512, y: 590)

    let halo = gradient(
        [Palette.cyan.copy(alpha: 0.28)!, Palette.cyan.copy(alpha: 0)!],
        locations: [0, 1]
    )
    context.drawRadialGradient(
        halo, startCenter: center, startRadius: 0, endCenter: center, endRadius: 330, options: []
    )

    drawRing(context, center: center, radius: 250, width: 12, color: Palette.cyan.copy(alpha: 0.85)!, glow: 26)
    drawRing(context, center: center, radius: 200, width: 26, color: Palette.cyan.copy(alpha: 0.55)!, glow: 18, dash: [34, 22])
    drawArc(context, center: center, radius: 150, width: 18, color: Palette.cyan, start: .pi * 0.15, end: .pi * 0.85, glow: 30)
    drawArc(context, center: center, radius: 150, width: 18, color: Palette.cyan, start: .pi * 1.15, end: .pi * 1.85, glow: 30)
    drawArc(context, center: center, radius: 150, width: 18, color: Palette.deepCyan, start: .pi * 0.9, end: .pi * 1.1, glow: 12)
    drawArc(context, center: center, radius: 150, width: 18, color: Palette.deepCyan, start: -.pi * 0.1, end: .pi * 0.1, glow: 12)

    let core = gradient(
        [
            CGColor(red: 1, green: 1, blue: 1, alpha: 1),
            Palette.cyan,
            Palette.cyan.copy(alpha: 0)!
        ],
        locations: [0, 0.45, 1]
    )
    context.saveGState()
    context.setShadow(offset: .zero, blur: 40, color: Palette.cyan)
    context.drawRadialGradient(
        core, startCenter: center, startRadius: 0, endCenter: center, endRadius: 92, options: []
    )
    context.restoreGState()

    let bar = CGRect(x: 232, y: 222, width: 560, height: 76)
    let barPath = CGPath(roundedRect: bar, cornerWidth: 38, cornerHeight: 38, transform: nil)
    context.addPath(barPath)
    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.78))
    context.fillPath()
    context.addPath(barPath)
    context.setStrokeColor(Palette.cyan.copy(alpha: 0.45)!)
    context.setLineWidth(3)
    context.strokePath()

    let spacing = bar.width / CGFloat(Palette.agents.count)
    for (index, color) in Palette.agents.enumerated() {
        let x = bar.minX + spacing * (CGFloat(index) + 0.5)
        let dot = CGPoint(x: x, y: bar.midY)
        context.saveGState()
        context.setShadow(offset: .zero, blur: 22, color: color)
        context.setFillColor(color)
        context.addArc(center: dot, radius: 18, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        context.fillPath()
        context.restoreGState()
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.75))
        context.addArc(center: CGPoint(x: dot.x - 5, y: dot.y + 6), radius: 5, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        context.fillPath()
    }
    context.restoreGState()

    context.saveGState()
    context.addPath(tilePath)
    context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
    context.setLineWidth(3)
    context.strokePath()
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
