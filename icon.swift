// Draws the launcher's own icon (a gold dial with a play mark) as a 1024 px PNG.
import AppKit

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let gold = NSColor(red: 0.86, green: 0.70, blue: 0.40, alpha: 1)
let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGradient(starting: NSColor(red: 0.62, green: 0.09, blue: 0.11, alpha: 1),
           ending: NSColor(red: 0.09, green: 0.03, blue: 0.04, alpha: 1))!.draw(in: tile, angle: -70)
gold.setStroke()
gold.setFill()
let ring = NSBezierPath(ovalIn: NSRect(x: 232, y: 232, width: 560, height: 560))
ring.lineWidth = 26
ring.stroke()
for i in 0..<12 {
    let a = CGFloat(i) * .pi / 6
    let tick = NSBezierPath()
    tick.move(to: NSPoint(x: 512 + cos(a) * 220, y: 512 + sin(a) * 220))
    tick.line(to: NSPoint(x: 512 + cos(a) * 250, y: 512 + sin(a) * 250))
    tick.lineWidth = 18
    tick.stroke()
}
let play = NSBezierPath()
play.move(to: NSPoint(x: 432, y: 372))
play.line(to: NSPoint(x: 432, y: 652))
play.line(to: NSPoint(x: 668, y: 512))
play.close()
play.fill()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
