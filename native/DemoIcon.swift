import AppKit

// Build an opaque, original demo icon without requiring external design tools.
let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
    bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let context = NSGraphicsContext(bitmapImageRep: image)!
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
try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "DemoIcon.png"))
