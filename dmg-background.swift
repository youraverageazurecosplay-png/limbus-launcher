import AppKit

// Draws the disk image window: an arrow from the app to Applications.
let out = CommandLine.arguments[1]
for (scale, name) in [(1, "background.png"), (2, "background@2x.png")] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640 * scale, pixelsHigh: 400 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: 640, height: 400)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor(white: 0.95, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: 640, height: 400).fill()
    let ink = NSColor(red: 0.62, green: 0.09, blue: 0.11, alpha: 1)
    ink.setStroke()
    let arrow = NSBezierPath()
    arrow.lineWidth = 7
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 265, y: 210)); arrow.line(to: NSPoint(x: 375, y: 210))
    arrow.move(to: NSPoint(x: 350, y: 232)); arrow.line(to: NSPoint(x: 375, y: 210)); arrow.line(to: NSPoint(x: 350, y: 188))
    arrow.stroke()
    let text = "Drag Limbus Launcher to Applications" as NSString
    let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 18, weight: .semibold),
                                               .foregroundColor: NSColor(white: 0.15, alpha: 1)]
    text.draw(at: NSPoint(x: (640 - text.size(withAttributes: style).width) / 2, y: 325), withAttributes: style)
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}
