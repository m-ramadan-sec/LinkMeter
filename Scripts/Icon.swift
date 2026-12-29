import AppKit

// Draw a split chain link and a meter needle at each native backing scale.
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
    NSGradient(colors: [rgb(6, 22, 38), rgb(16, 45, 66)])!.draw(
      in: tile, angle: 70)
    tile.lineWidth = 6
    NSColor.white.withAlphaComponent(0.2).setStroke()
    tile.stroke()
    let context = graphics.cgContext
    context.translateBy(x: 512, y: 512)
    context.rotate(by: .pi / 4)
    let compact = n <= 32
    // The broken link leaves a channel for the speedometer needle.
    func half(_ color: NSColor) {
      let arc = NSBezierPath()
      arc.move(to: NSPoint(x: -63, y: 145))
      arc.line(to: NSPoint(x: -183, y: 145))
      arc.appendArc(
        withCenter: NSPoint(x: -183, y: 0), radius: 145,
        startAngle: 90, endAngle: 270)
      arc.line(to: NSPoint(x: -63, y: -145))
      arc.lineWidth = compact ? 98 : 92
      arc.lineCapStyle = .round
      color.setStroke()
      arc.stroke()
    }
    let pearl = rgb(244, 249, 250)
    let green = rgb(63, 229, 190)
    half(green)
    context.rotate(by: .pi)
    half(pearl)
    context.rotate(by: .pi)
    let pointer = NSBezierPath()
    pointer.move(to: NSPoint(x: -89, y: 65))
    pointer.line(to: NSPoint(x: 207, y: 10))
    pointer.curve(
      to: NSPoint(x: 207, y: -10),
      controlPoint1: NSPoint(x: 220, y: 8), controlPoint2: NSPoint(x: 220, y: -8))
    pointer.line(to: NSPoint(x: -89, y: -65))
    pointer.appendArc(
      withCenter: NSPoint(x: -101, y: 0), radius: 66,
      startAngle: -79.5, endAngle: -280.5, clockwise: true)
    pointer.close()
    if !compact {
      pointer.appendOval(in: NSRect(x: -125, y: -24, width: 48, height: 48))
      pointer.windingRule = .evenOdd
    }
    pearl.setFill()
    pointer.fill()
    NSGraphicsContext.current = nil
    let suffix = scale == 2 ? "@2x" : ""
    try rep.representation(using: .png, properties: [:])!.write(
      to: root.appendingPathComponent("icon_\(side)x\(side)\(suffix).png"))
  }
}
