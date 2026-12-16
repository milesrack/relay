import AppKit

func render(_ size: Int, _ file: String, _ menu: Bool = false) {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
  RelayMark.draw(NSRect(x: 0, y: 0, width: size, height: size), template: menu)
  NSGraphicsContext.restoreGraphicsState()
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    render(
      size * scale, ".build/Relay.iconset/icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    )
  }
}
for n in [18, 36, 144] { render(n, ".build/menu\(n).png", true) }
let preview = NSImage(size: NSSize(width: 210, height: 42))
preview.lockFocus()
for x in [0, 105] {
  (x == 0 ? NSColor.white : NSColor.darkGray).setFill()
  NSRect(x: x, y: 0, width: 105, height: 42).fill()
  for n in [18, 36] {
    let rect = NSRect(x: x + (n == 18 ? 13 : 48), y: (42 - n) / 2, width: n, height: n)
    let icon = NSImage(contentsOfFile: ".build/menu\(n).png")!
    if x > 0 {
      icon.lockFocus()
      NSColor.white.setFill()
      NSRect(origin: .zero, size: icon.size).fill(using: .sourceAtop)
      icon.unlockFocus()
    }
    icon.draw(in: rect)
  }
}
preview.unlockFocus()
try! NSBitmapImageRep(data: preview.tiffRepresentation!)!.representation(
  using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/tiny.png"))
