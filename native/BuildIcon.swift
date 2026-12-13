// Run on the macOS build host only. Decode by content, regardless of file extension.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum IconError: Error { case invalidImage, cannotRender, cannotEncode, invalidOutput }

func decode(_ bytes: Data) throws -> CGImage {
    guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
          let meta = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = meta[kCGImagePropertyPixelWidth] as? Int,
          let height = meta[kCGImagePropertyPixelHeight] as? Int,
          (1...16384).contains(width), (1...16384).contains(height) else {
        throw IconError.invalidImage
    }
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 1024
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
        throw IconError.invalidImage
    }
    return image
}

func canvas(_ width: Int, _ height: Int) throws -> CGContext {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: width * 4, space: space,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        throw IconError.cannotRender
    }
    ctx.setFillColor(red: 0.04, green: 0.04, blue: 0.065, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.interpolationQuality = .high
    return ctx
}

// Keep the demo distinct from the existing public-service artwork in the web bundle.
func matchesSiteMark(_ image: CGImage, _ reference: CGImage) throws -> Bool {
    func sample(_ input: CGImage) throws -> [UInt8] {
        let ctx = try canvas(32, 32)
        ctx.draw(input, in: CGRect(x: 0, y: 0, width: 32, height: 32))
        guard let pixels = ctx.data else { throw IconError.cannotRender }
        return Array(UnsafeRawBufferPointer(start: pixels, count: 32 * 32 * 4))
    }
    let a = try sample(image), b = try sample(reference)
    var distance = 0
    for i in a.indices where i % 4 != 3 {
        distance += abs(Int(a[i]) - Int(b[i]))
    }
    return distance < 32 * 32 * 3 * 12
}

func encode(_ image: CGImage, as format: UTType) throws -> Data {
    let result = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(result, format.identifier as CFString, 1, nil) else {
        throw IconError.cannotEncode
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw IconError.cannotEncode }
    return result as Data
}

func pngIcon(_ image: CGImage) throws -> Data {
    let ctx = try canvas(1024, 1024)
    let scale = 1024 / CGFloat(max(image.width, image.height))
    let w = (CGFloat(image.width) * scale).rounded()
    let h = (CGFloat(image.height) * scale).rounded()
    ctx.draw(image, in: CGRect(x: (1024-w)/2, y: (1024-h)/2, width: max(1,w), height: max(1,h)))
    guard let rendered = ctx.makeImage() else { throw IconError.cannotRender }
    let png = try encode(rendered, as: .png)
    guard png.count > 25, png.starts(with: [137,80,78,71,13,10,26,10]),
          png[25] == 2, let decoded = CGImageSourceCreateWithData(png as CFData, nil),
          let check = CGImageSourceCreateImageAtIndex(decoded, 0, nil),
          check.width == 1024, check.height == 1024 else { throw IconError.invalidOutput }
    return png
}

func run() throws {
    let args = CommandLine.arguments
    guard args.count == 4 else { throw IconError.invalidImage }
    // Smoke-test both formats even when the current upload uses the fallback.
    guard let test = try canvas(192, 96).makeImage() else { throw IconError.cannotRender }
    for type in [UTType.jpeg, UTType.png] {
        _ = try pngIcon(decode(encode(test, as: type)))
    }
    print("Verified JPEG and PNG conversion to opaque 1024 x 1024 PNG")
    let input = try decode(Data(contentsOf: URL(fileURLWithPath: args[1])))
    let site = try decode(Data(contentsOf: URL(fileURLWithPath: args[2])))
    if try matchesSiteMark(input, site) {
        print("::warning file=native/AppIcon.png::Using the template icon until the website's agency logo is replaced with original demo artwork.")
        return
    }
    try pngIcon(input).write(to: URL(fileURLWithPath: args[3]), options: .atomic)
    print("Installed native/AppIcon.png as a 1024 x 1024 PNG")
}

do {
    try run()
} catch {
    print("::error file=native/AppIcon.png::Could not prepare the icon (\(error)). Use a readable JPEG or PNG image.")
    exit(1)
}
