#!/usr/bin/env swift
import AppKit
import CoreImage
import Foundation

let args = CommandLine.arguments
let outPath = args.count > 1 ? args[1] : "Resources/AppIcon.icns"
let icnsURL = URL(fileURLWithPath: outPath)
let srcURL = icnsURL.deletingLastPathComponent().appendingPathComponent("AppIconSource.png")
guard let ciSrc = CIImage(contentsOf: srcURL) else {
    fputs("Error: missing \(srcURL.path)\n", stderr); exit(1)
}

let size: CGFloat = 1024, bodySize: CGFloat = 824, inset: CGFloat = 100
let scale = (bodySize * 0.88) / ciSrc.extent.width
let dx = (bodySize - ciSrc.extent.width * scale) / 2 - 10
let dy = (bodySize - ciSrc.extent.height * scale) / 2 + 12
let clamped = ciSrc.clampedToExtent()
    .transformed(by: CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(translationX: dx, y: dy)))
    .cropped(to: CGRect(x: 0, y: 0, width: bodySize, height: bodySize))
guard let bodyCG = CIContext().createCGImage(clamped, from: CGRect(x: 0, y: 0, width: bodySize, height: bodySize)) else { exit(1) }
let bodyImage = NSImage(cgImage: bodyCG, size: NSSize(width: bodySize, height: bodySize))

func bitmap(_ px: Int) -> NSBitmapImageRep {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    r.size = NSSize(width: px, height: px); return r
}

let master = bitmap(Int(size))
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: master)
let ctx = NSGraphicsContext.current!.cgContext
ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))
let bodyRect = CGRect(x: inset, y: inset, width: bodySize, height: bodySize)
let squircle = NSBezierPath(roundedRect: bodyRect, xRadius: 185, yRadius: 185)
ctx.saveGState()
let sh = NSShadow(); sh.shadowColor = NSColor(srgbRed: 0.12, green: 0.14, blue: 0.13, alpha: 0.26); sh.shadowOffset = NSSize(width: 0, height: -14); sh.shadowBlurRadius = 28; sh.set()
NSColor(srgbRed: 0.945, green: 0.937, blue: 0.914, alpha: 1).setFill(); squircle.fill()
ctx.restoreGState()
ctx.saveGState(); squircle.addClip(); bodyImage.draw(in: bodyRect)
NSColor(white: 1, alpha: 0.35).setStroke(); squircle.lineWidth = 2.5; squircle.stroke()
ctx.restoreGState(); NSGraphicsContext.restoreGraphicsState()

let iconsetURL = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
let masterImage = NSImage(size: NSSize(width: size, height: size)); masterImage.addRepresentation(master)
for (name, px) in [("icon_16x16.png", 16), ("icon_16x16@2x.png", 32), ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64), ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256), ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512), ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)] {
    let r = bitmap(px); NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    NSGraphicsContext.current?.imageInterpolation = .high; masterImage.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try r.representation(using: .png, properties: [:])!.write(to: iconsetURL.appendingPathComponent(name))
}
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil"); p.arguments = ["-c", "icns", iconsetURL.path, "-o", icnsURL.path]
try p.run(); p.waitUntilExit(); try? FileManager.default.removeItem(at: iconsetURL)
exit(p.terminationStatus)
