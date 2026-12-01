#!/usr/bin/env swift
// Generates Resources/AppIcon.icns and Resources/MenuBarIcon{,@2x}.png from vector drawing code.
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func render(size: Int, draw: (CGRect) -> Void) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(CGRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func drawAppIcon(_ r: CGRect) {
    let s = r.width / 1024
    func p(_ v: CGFloat) -> CGFloat { v * s }

    // Squircle tile (macOS template: 824pt body inside 1024 canvas)
    let tile = CGRect(x: p(100), y: p(100), width: p(824), height: p(824))
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: p(185), yRadius: p(185))

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    shadow.shadowBlurRadius = p(28)
    shadow.shadowOffset = NSSize(width: 0, height: -p(12))
    shadow.set()
    color(0x0B1026).setFill()
    tilePath.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    tilePath.addClip()
    NSGradient(colors: [color(0x0A0F2C), color(0x3B1FA8), color(0x7C3AED)],
               atLocations: [0, 0.62, 1], colorSpace: .sRGB)!.draw(in: tile, angle: 55)
    // Cyan glow bottom-left, magenta glow top-right
    NSGradient(colors: [color(0x22D3EE, 0.55), color(0x22D3EE, 0)])!
        .draw(fromCenter: CGPoint(x: p(260), y: p(220)), radius: 0, toCenter: CGPoint(x: p(260), y: p(220)), radius: p(520), options: [])
    NSGradient(colors: [color(0xF472B6, 0.35), color(0xF472B6, 0)])!
        .draw(fromCenter: CGPoint(x: p(820), y: p(860)), radius: 0, toCenter: CGPoint(x: p(820), y: p(860)), radius: p(420), options: [])
    // Glass highlight
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.22), NSColor.white.withAlphaComponent(0)])!
        .draw(in: CGRect(x: tile.minX, y: tile.midY + p(120), width: tile.width, height: tile.height / 2 - p(120)), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Inner rim
    NSColor.white.withAlphaComponent(0.18).setStroke()
    tilePath.lineWidth = p(3)
    tilePath.stroke()

    // Touch Bar strip
    let bar = CGRect(x: p(172), y: p(396), width: p(680), height: p(232))
    let barPath = NSBezierPath(roundedRect: bar, xRadius: p(58), yRadius: p(58))
    NSGraphicsContext.saveGraphicsState()
    let barShadow = NSShadow()
    barShadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
    barShadow.shadowBlurRadius = p(36)
    barShadow.shadowOffset = NSSize(width: 0, height: -p(16))
    barShadow.set()
    color(0x05060D).setFill()
    barPath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [color(0x14172B), color(0x05060D)])!.draw(in: barPath, angle: -90)
    NSColor.white.withAlphaComponent(0.16).setStroke()
    barPath.lineWidth = p(3)
    barPath.stroke()

    // Run (green)
    let runCenter = CGPoint(x: bar.minX + p(118), y: bar.midY)
    let run = NSBezierPath(roundedRect: CGRect(x: runCenter.x - p(70), y: runCenter.y - p(70), width: p(140), height: p(140)),
                           xRadius: p(36), yRadius: p(36))
    NSGradient(colors: [color(0x4ADE80), color(0x16A34A)])!.draw(in: run, angle: -90)
    let tri = NSBezierPath()
    tri.move(to: CGPoint(x: runCenter.x - p(18), y: runCenter.y - p(32)))
    tri.line(to: CGPoint(x: runCenter.x - p(18), y: runCenter.y + p(32)))
    tri.line(to: CGPoint(x: runCenter.x + p(36), y: runCenter.y))
    tri.close()
    NSColor.white.setFill()
    tri.fill()

    // Gauges (usage bars)
    let gaugeX = bar.minX + p(240)
    let gauges: [(CGFloat, UInt32, UInt32)] = [(0.78, 0x22D3EE, 0x3B82F6), (0.52, 0xFDE047, 0xF59E0B), (0.34, 0xF472B6, 0xA855F7)]
    for (i, g) in gauges.enumerated() {
        let y = bar.midY + p(48) - CGFloat(i) * p(48)
        let track = CGRect(x: gaugeX, y: y - p(10), width: p(250), height: p(20))
        color(0xFFFFFF, 0.12).setFill()
        NSBezierPath(roundedRect: track, xRadius: p(10), yRadius: p(10)).fill()
        let fill = CGRect(x: track.minX, y: track.minY, width: track.width * g.0, height: track.height)
        NSGradient(colors: [color(g.1), color(g.2)])!.draw(in: NSBezierPath(roundedRect: fill, xRadius: p(10), yRadius: p(10)), angle: 0)
    }

    // Stop (red)
    let stopCenter = CGPoint(x: bar.maxX - p(104), y: bar.midY)
    let stop = NSBezierPath(roundedRect: CGRect(x: stopCenter.x - p(70), y: stopCenter.y - p(70), width: p(140), height: p(140)),
                            xRadius: p(36), yRadius: p(36))
    NSGradient(colors: [color(0xFB7185), color(0xDC2626)])!.draw(in: stop, angle: -90)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: CGRect(x: stopCenter.x - p(26), y: stopCenter.y - p(26), width: p(52), height: p(52)),
                 xRadius: p(10), yRadius: p(10)).fill()

    // Touch indicator dots under the strip
    for (i, c) in [0x4ADE80, 0x22D3EE, 0xF472B6].enumerated() {
        let d = CGRect(x: tile.midX - p(54) + CGFloat(i) * p(54) - p(11), y: p(300), width: p(22), height: p(22))
        color(UInt32(c), 0.95).setFill()
        NSBezierPath(ovalIn: d).fill()
    }
}

/// Monochrome glyph for the menu bar (template image: macOS tints it for light/dark mode).
func drawMenuGlyph(_ r: CGRect) {
    let s = r.width / 36
    NSColor.black.setStroke()
    NSColor.black.setFill()
    let bar = NSBezierPath(roundedRect: CGRect(x: 2.5 * s, y: 10 * s, width: 31 * s, height: 16 * s), xRadius: 6 * s, yRadius: 6 * s)
    bar.lineWidth = 2.4 * s
    bar.stroke()
    let tri = NSBezierPath()
    tri.move(to: CGPoint(x: 9 * s, y: 14.5 * s))
    tri.line(to: CGPoint(x: 9 * s, y: 21.5 * s))
    tri.line(to: CGPoint(x: 15 * s, y: 18 * s))
    tri.close()
    tri.fill()
    NSBezierPath(roundedRect: CGRect(x: 19.5 * s, y: 17 * s, width: 9 * s, height: 2.2 * s), xRadius: 1.1 * s, yRadius: 1.1 * s).fill()
    NSBezierPath(roundedRect: CGRect(x: 19.5 * s, y: 13.6 * s, width: 5.5 * s, height: 2.2 * s), xRadius: 1.1 * s, yRadius: 1.1 * s).fill()
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".").appendingPathComponent("Resources")
let iconset = root.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(Int, String)] = [(16, "16x16"), (32, "16x16@2x"), (32, "32x32"), (64, "32x32@2x"), (128, "128x128"),
                              (256, "128x128@2x"), (256, "256x256"), (512, "256x256@2x"), (512, "512x512"), (1024, "512x512@2x")]
for (px, name) in sizes {
    try render(size: px, draw: drawAppIcon).write(to: iconset.appendingPathComponent("icon_\(name).png"))
}
try render(size: 1024, draw: drawAppIcon).write(to: root.appendingPathComponent("AppIcon-preview.png"))
try render(size: 18, draw: drawMenuGlyph).write(to: root.appendingPathComponent("MenuBarIcon.png"))
try render(size: 36, draw: drawMenuGlyph).write(to: root.appendingPathComponent("MenuBarIcon@2x.png"))

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("AppIcon.icns").path]
try task.run()
task.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print("Icons generated in \(root.path)")
