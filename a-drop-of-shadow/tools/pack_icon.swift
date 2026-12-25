// Package one full-bleed square master for Godot, macOS and Windows.
// Run through build_icon.py. Keep iconsets outside the Godot resource tree.
import Foundation
import CoreGraphics
import ImageIO

let input = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
      let master = CGImageSourceCreateImageAtIndex(source, 0, nil),
      master.width == master.height, master.width >= 1024 else {
    fatalError("Expected square PNG artwork of at least 1024 px")
}

func raster(_ side: Int, dock: Bool) -> CGContext {
    let size = CGFloat(side)
    // Use every pixel at the smallest Windows size. Match the macOS
    // artwork bounds at 824/1024, gaining a little area at 16 and 32.
    let margin = dock ? (side <= 32 ? size / 16 : (size * 100 / 1024).rounded()) :
                         (side < 32 ? 0 : (size / 32).rounded())
    let bounds = CGRect(x: 0, y: 0, width: size, height: size)
    let rect = bounds.insetBy(dx: margin, dy: margin)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                            bytesPerRow: side * 4, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                CGBitmapInfo.byteOrder32Big.rawValue)!
    context.clear(bounds)
    let radius = rect.width * (dock ? 0.225 : 0.192)
    let mask = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    if dock && side >= 64 {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -size / 78), blur: size / 38,
                          color: CGColor(gray: 0, alpha: 0.26))
        context.addPath(mask)
        context.fillPath()
        context.restoreGState()
    }
    context.addPath(mask)
    context.clip()
    context.interpolationQuality = .high
    context.draw(master, in: rect)
    return context
}

func png(_ side: Int, dock: Bool) -> Data {
    let context = raster(side, dock: dock)
    let bytes = NSMutableData()
    let target = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(target, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(target))
    return bytes as Data
}

// Finder reads the standard 16 and 32 point slots as planar ARGB.
// Use literal runs, up to 128 samples per run, for these two tiny images.
func smallIcon(_ side: Int) -> Data {
    let context = raster(side, dock: true)
    return withExtendedLifetime(context) {
        let rgba = context.data!.assumingMemoryBound(to: UInt8.self)
        var planar = Data("ARGB".utf8)
        for channel in [3, 0, 1, 2] {
            for i in 0 ..< side * side {
                if i % 128 == 0 { planar.append(127) }
                let alpha = Int(rgba[4*i+3])
                let v = Int(rgba[4*i+channel])
                let straight = (255*v + alpha/2) / max(1, alpha)
                planar.append(UInt8(clamping: channel == 3 ? alpha : straight))
            }
        }
        return planar
    }
}

try png(1024, dock: false).write(to: dest.appendingPathComponent("sprout_icon.png"))
// ICNS keeps separate entries for Retina assets even when the pixel
// dimensions match those of a different point size.
func chunk(_ kind: String, _ payload: Data) -> Data {
    var data = Data(kind.utf8)
    withUnsafeBytes(of: UInt32(payload.count + 8).bigEndian) { data.append(contentsOf: $0) }
    data.append(payload)
    return data
}
var representations = Data()
for (points, standard, retina) in [(16, "ic04", "ic11"), (32, "ic05", "ic12"),
                                  (128, "ic07", "ic13"), (256, "ic08", "ic14"),
                                  (512, "ic09", "ic10")] {
    representations.append(chunk(standard, points <= 32 ? smallIcon(points) : png(points, dock: true)))
    representations.append(chunk(retina, png(points * 2, dock: true)))
}
try chunk("icns", representations).write(to: dest.appendingPathComponent("sprout_icon.icns"))

// ICONDIR, six ICONDIRENTRY records, then their PNG payloads. Each size is
// sampled from the master, not from another resolution of the icon.
let sizes = [16, 32, 48, 64, 128, 256]
var ico = Data([0, 0, 1, 0, UInt8(sizes.count), 0])
var pixels = Data()
for side in sizes {
    let blob = png(side, dock: false)
    let edge = UInt8(truncatingIfNeeded: side)  // 0 encodes 256
    ico.append(contentsOf: [edge, edge, 0, 0, 1, 0, 32, 0])
    for value in [blob.count, 6 + sizes.count * 16 + pixels.count] {
        withUnsafeBytes(of: UInt32(value).littleEndian) { ico.append(contentsOf: $0) }
    }
    pixels.append(blob)
}
ico.append(pixels)
try ico.write(to: dest.appendingPathComponent("sprout_icon.ico"))
