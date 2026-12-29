import AppKit

// A download arrow doubles as the needle of an open dial.
let root = URL(fileURLWithPath: "Assets/LinkMeter.iconset")
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
  NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
}
for side in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = side * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = graphics
    graphics.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840), xRadius: 192, yRadius: 192)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -15)
    shadow.shadowBlurRadius = 25
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
    shadow.set()
    rgb(10, 30, 52).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [rgb(8, 20, 50), rgb(18, 55, 99), rgb(30, 114, 140)])!.draw(
      in: tile, angle: 70)
    tile.lineWidth = 6
    NSColor.white.withAlphaComponent(0.2).setStroke()
    tile.stroke()
    let center = NSPoint(x: 512, y: 480)
    let ring = NSBezierPath()
    ring.appendArc(withCenter: center, radius: 279, startAngle: -32, endAngle: 212)
    ring.lineWidth = 83
    ring.lineCapStyle = .round
    rgb(41, 228, 204).setStroke()
    ring.stroke()
    let sheen = NSBezierPath()
    sheen.appendArc(withCenter: center, radius: 279, startAngle: 58, endAngle: 212)
    sheen.lineWidth = 83
    sheen.lineCapStyle = .round
    rgb(105, 194, 255).setStroke()
    sheen.stroke()
    if n > 32 {
      for i in 0...6 {
        let a = Double(i) * Double.pi / 6
        let mark = NSBezierPath()
        mark.move(to: NSPoint(x: 512 + 190 * cos(a), y: 480 + 190 * sin(a)))
        mark.line(to: NSPoint(x: 512 + 207 * cos(a), y: 480 + 207 * sin(a)))
        mark.lineWidth = 12
        mark.lineCapStyle = .round
        NSColor.white.withAlphaComponent(0.52).setStroke()
        mark.stroke()
      }
    }
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 616, y: 609))
    arrow.line(to: NSPoint(x: 438, y: 243))
    arrow.move(to: NSPoint(x: 370, y: 419))
    arrow.line(to: NSPoint(x: 438, y: 243))
    arrow.line(to: NSPoint(x: 633, y: 305))
    arrow.lineWidth = 81
    arrow.lineJoinStyle = .round
    arrow.lineCapStyle = .round
    NSColor.white.setStroke()
    arrow.stroke()
    NSGraphicsContext.current = nil
    let suffix = scale == 2 ? "@2x" : ""
    try rep.representation(using: .png, properties: [:])!.write(
      to: root.appendingPathComponent("icon_\(side)x\(side)\(suffix).png"))
  }
}
