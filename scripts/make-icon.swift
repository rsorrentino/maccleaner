// Draws the app icon. Run: swift scripts/make-icon.swift && iconutil -c icns assets/AppIcon.iconset -o assets/AppIcon.icns
import AppKit

func color(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
}

/// A broom sweeping up sparkles, drawn on a 1024 point canvas.
func draw() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: color(23, 92, 190), ending: color(64, 196, 214))!.draw(in: tile, angle: 90)

    let tilt = NSAffineTransform()
    tilt.translateX(by: 530, yBy: 520)
    tilt.rotate(byDegrees: -38)
    NSGraphicsContext.saveGraphicsState()
    tilt.concat()
    color(255, 255, 255).setFill()
    NSBezierPath(roundedRect: NSRect(x: -28, y: 0, width: 56, height: 360), xRadius: 28, yRadius: 28).fill()
    color(255, 196, 61).setFill()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: -80, y: -10))
    head.line(to: NSPoint(x: 80, y: -10))
    head.line(to: NSPoint(x: 175, y: -270))
    head.curve(to: NSPoint(x: -175, y: -270), controlPoint1: NSPoint(x: 60, y: -315), controlPoint2: NSPoint(x: -60, y: -315))
    head.close()
    head.fill()
    color(214, 140, 20).setStroke()
    for x in [-90.0, 0, 90] {
        let bristle = NSBezierPath()
        bristle.move(to: NSPoint(x: x * 0.45, y: -90))
        bristle.line(to: NSPoint(x: x, y: -270))
        bristle.lineWidth = 16
        bristle.lineCapStyle = .round
        bristle.stroke()
    }
    color(232, 85, 75).setFill()
    NSBezierPath(roundedRect: NSRect(x: -98, y: -48, width: 196, height: 76), xRadius: 24, yRadius: 24).fill()
    NSGraphicsContext.restoreGraphicsState()

    color(255, 255, 255).setFill()
    for (x, y, r) in [(690.0, 340.0, 76.0), (805.0, 475.0, 40.0), (560.0, 225.0, 36.0)] {
        let star = NSBezierPath()
        star.move(to: NSPoint(x: x, y: y + r))
        for (dx, dy) in [(r, 0.0), (0.0, -r), (-r, 0.0), (0.0, r)] {
            star.curve(to: NSPoint(x: x + dx, y: y + dy), controlPoint1: NSPoint(x: x, y: y), controlPoint2: NSPoint(x: x, y: y))
        }
        star.fill()
    }
}

let folder = URL(filePath: "assets/AppIcon.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let shrink = NSAffineTransform()
        shrink.scale(by: CGFloat(pixels) / 1024)
        shrink.concat()
        draw()
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
    }
}
