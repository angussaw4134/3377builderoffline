import AppKit

// Build an opaque, original demo icon without requiring external design tools.
guard let bitmap = CGContext(data: nil, width: 1024, height: 1024,
    bitsPerComponent: 8, bytesPerRow: 4096, space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
    fatalError("Unable to create the icon bitmap.")
}
let context = NSGraphicsContext(cgContext: bitmap, flipped: false)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
NSColor(red: 0.09, green: 0.06, blue: 0.17, alpha: 1).setFill()
NSBezierPath(rect: NSRect(x: 0, y: 0, width: 1024, height: 1024)).fill()
func label(_ text: String, _ size: CGFloat, _ y: CGFloat, _ color: NSColor) {
    let style: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: .black), .foregroundColor: color
    ]
    let title = NSAttributedString(string: text, attributes: style)
    title.draw(at: NSPoint(x: (1024 - title.size().width) / 2, y: y))
}
label("LH", 458, 349, NSColor(red: 0.78, green: 0.68, blue: 1, alpha: 1))
label("DEMO", 178, 152, .systemYellow)
NSGraphicsContext.restoreGraphicsState()
guard let pixels = bitmap.makeImage(),
      let png = NSBitmapImageRep(cgImage: pixels).representation(using: .png, properties: [:])
else { fatalError("Unable to encode the icon.") }
try png.write(to: URL(fileURLWithPath: "DemoIcon.png"))
