// Composites design/Folio.icon/Assets/{background,sheet,glyph}.svg into an .icns (16…512 pt @1x/@2x).
// Usage: swift scripts/render-icon.swift <Folio.icon/Assets> <out.icns>
// ImageIO writes the icns directly: iconutil needs the system temp folder, which the build sandbox blocks.
// shortcut: Fallback ohne Glas-Effekt und Varianten, ersetzen, sobald actool (Xcode) im Build verfügbar ist
import AppKit
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 3 else { FileHandle.standardError.write("usage: render-icon.swift <assets> <out.icns>\n".data(using: .utf8)!); exit(2) }
let assets = URL(fileURLWithPath: args[1])
let layers = ["background", "sheet", "glyph"].map { name -> NSImage in
    guard let image = NSImage(contentsOf: assets.appendingPathComponent("\(name).svg")) else { fatalError("cannot read \(name).svg") }
    return image
}
let sizes = [16, 32, 128, 256, 512].flatMap { points in [(points, 1), (points, 2)] }
guard let icns = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, UTType.icns.identifier as CFString, sizes.count, nil)
else { fatalError("cannot create \(args[2])") }

for (points, scale) in sizes {
    let px = points * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("cannot draw \(px) px") }
    NSGraphicsContext.current = ctx
    // macOS grid: 824/1024 body with ~185/1024 corner radius; without a .icon the system adds no mask itself.
    let s = CGFloat(px) / 1024, body = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s).addClip()
    for layer in layers { layer.draw(in: body) }
    NSGraphicsContext.restoreGraphicsState()
    let dpi = 72 * scale // tells 16@2x apart from 32@1x
    CGImageDestinationAddImage(icns, rep.cgImage!, [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary)
}
guard CGImageDestinationFinalize(icns) else { fatalError("cannot write \(args[2])") }
