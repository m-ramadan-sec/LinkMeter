import AppKit

// Two offset folded strokes form an L and a descending M.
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
    NSGradient(colors: [rgb(6, 15, 31), rgb(13, 31, 52), rgb(23, 55, 80)])!.draw(
      in: tile, angle: 70)
    tile.lineWidth = 6
    NSColor.white.withAlphaComponent(0.2).setStroke()
    tile.stroke()
    func facet(_ points: [(Int, Int)], _ colors: [NSColor], _ angle: CGFloat = 90) {
      let path = NSBezierPath()
      for (i, pair) in points.enumerated() {
        let point = NSPoint(x: pair.0, y: 1024 - pair.1)
        if i == 0 { path.move(to: point) } else { path.line(to: point) }
      }
      path.close()
      NSGradient(colors: colors)!.draw(in: path, angle: angle)
    }
    let cyan = rgb(56, 226, 241)
    let mint = rgb(111, 255, 205)
    let blue = rgb(51, 131, 255)
    let ice = rgb(213, 255, 250)
    facet([(268, 285), (389, 285), (323, 623), (182, 730)], [blue, cyan, ice], 72)
    facet([(182, 730), (323, 623), (507, 623), (417, 730)], [rgb(34, 93, 210), cyan], -20)
    facet(
      [(365, 581), (422, 285), (534, 285), (575, 473), (493, 580), (474, 471), (452, 581)],
      [blue, cyan], 84)
    facet(
      [(493, 580), (534, 285), (613, 441), (728, 285), (843, 285), (589, 602)], [cyan, mint, ice],
      54)
    facet(
      [(728, 285), (843, 285), (776, 622), (829, 622), (679, 768), (587, 622), (652, 622)],
      [blue, cyan, mint], 80)
    NSGraphicsContext.current = nil
    let suffix = scale == 2 ? "@2x" : ""
    try rep.representation(using: .png, properties: [:])!.write(
      to: root.appendingPathComponent("icon_\(side)x\(side)\(suffix).png"))
  }
}
