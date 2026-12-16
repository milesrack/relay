import AppKit

enum RelayMark {
  static func draw(_ rect: NSRect, template: Bool) {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let t = NSAffineTransform()
    t.translateX(by: rect.minX, yBy: rect.maxY)
    t.scaleX(by: rect.width / 100, yBy: -rect.height / 100)
    t.concat()
    if !template {
      let bg = NSBezierPath(
        roundedRect: NSRect(x: 9, y: 9, width: 82, height: 82), xRadius: 19, yRadius: 19)
      let shadow = NSShadow()
      shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
      shadow.shadowBlurRadius = 3
      shadow.shadowOffset = NSSize(width: 0, height: -1)
      NSGraphicsContext.saveGraphicsState()
      shadow.set()
      NSColor.black.setFill()
      bg.fill()
      NSGraphicsContext.restoreGraphicsState()
      NSGradient(
        starting: NSColor(srgbRed: 0.15, green: 0.39, blue: 0.92, alpha: 1),
        ending: NSColor(srgbRed: 0.03, green: 0.09, blue: 0.34, alpha: 1))!.draw(in: bg, angle: 72)
      NSColor.white.withAlphaComponent(0.22).setStroke()
      bg.lineWidth = 0.7
      bg.stroke()
    } else {
      let zoom = NSAffineTransform()
      zoom.translateX(by: -30, yBy: -30)
      zoom.scale(by: 1.6)
      zoom.concat()
    }
    let upper = NSBezierPath()
    upper.move(to: .init(x: 24, y: 61))
    upper.line(to: .init(x: 24, y: 35))
    upper.curve(
      to: .init(x: 36, y: 23), controlPoint1: .init(x: 24, y: 28),
      controlPoint2: .init(x: 29, y: 23))
    upper.line(to: .init(x: 53, y: 23))
    upper.curve(
      to: .init(x: 53, y: 54), controlPoint1: .init(x: 74, y: 23),
      controlPoint2: .init(x: 74, y: 54))
    upper.line(to: .init(x: 36, y: 54))
    upper.line(to: .init(x: 27, y: 62))
    upper.curve(
      to: .init(x: 24, y: 61), controlPoint1: .init(x: 25, y: 64),
      controlPoint2: .init(x: 24, y: 63))
    upper.close()
    upper.appendRoundedRect(
      NSRect(x: 36, y: 34, width: 21, height: template ? 11 : 9), xRadius: 4.5, yRadius: 4.5)
    upper.windingRule = .evenOdd
    (template ? NSColor.black : NSColor.white).setFill()
    upper.fill()
    let lower = NSBezierPath()
    lower.move(to: .init(x: 45, y: template ? 61 : 59))
    lower.line(to: .init(x: 54, y: template ? 61 : 59))
    lower.curve(
      to: .init(x: 73, y: 42), controlPoint1: .init(x: 65, y: 59),
      controlPoint2: .init(x: 72, y: 52))
    lower.curve(
      to: .init(x: 76, y: 50), controlPoint1: .init(x: 75, y: 44),
      controlPoint2: .init(x: 76, y: 47))
    lower.line(to: .init(x: 76, y: 76))
    lower.curve(
      to: .init(x: 73, y: 77), controlPoint1: .init(x: 76, y: 78),
      controlPoint2: .init(x: 75, y: 79))
    lower.line(to: .init(x: 64, y: 70))
    lower.line(to: .init(x: 56, y: 70))
    lower.close()
    (template ? NSColor.black : NSColor(srgbRed: 0.25, green: 1, blue: 0.86, alpha: 1)).setFill()
    lower.fill()
  }
  static let menu: NSImage = {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
      draw(rect, template: true)
      return true
    }
    image.isTemplate = true
    return image
  }()
}
