// Run from the project root with: swift tools/icon.swift
// Draw the same three speed stripes as the car and gantry at every icon size.
import Foundation
import CoreGraphics
import ImageIO

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    let c = { (shift: Int) in CGFloat((hex >> shift) & 255) / 255 }
    return CGColor(colorSpace: space, components: [c(16), c(8), c(0), alpha])!
}

func gradient(_ colors: [CGColor], _ stops: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
}

func outline(inset: CGFloat) -> CGPath {
    // Continuous-curvature corners and the standard macOS icon safe area.
    let path = CGMutablePath()
    let r = 512 - inset
    for i in 0..<512 {
        let a = CGFloat(i) * .pi / 256, x = cos(a), y = sin(a)
        let s = r / pow(pow(abs(x), 5.1) + pow(abs(y), 5.1), 1/5.1)
        let p = CGPoint(x: 512 + x*s, y: 512 + y*s)
        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.closeSubpath()
    return path
}

func stripes(size: Int, dy: CGFloat = 0) -> CGPath {
    let path = CGMutablePath()
    // Wider negative space in the tiny representations keeps the strokes distinct.
    let gap: CGFloat = size <= 16 ? 60 : size <= 32 ? 47 : 34
    let h: CGFloat = size <= 32 ? 404 : 380
    let slant = h * 0.56
    let width = (632 - slant - 2*gap) / 3
    let y = 512 - h/2 + dy
    for i in 0..<3 {
        let x = 196 + CGFloat(i) * (width + gap)
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: x + width, y: y))
        path.addLine(to: CGPoint(x: x + width + slant, y: y + h))
        path.addLine(to: CGPoint(x: x + slant, y: y + h))
        path.closeSubpath()
    }
    return path
}

func drawIcon(pixels: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels)/1024
    ctx.scaleBy(x: scale, y: scale)
    let face = outline(inset: 100)
    func fill(_ path: CGPath, _ ink: CGColor) {
        ctx.setFillColor(ink)
        ctx.addPath(path)
        ctx.fillPath()
    }
    func stroke(_ path: CGPath, _ ink: CGColor, _ width: CGFloat) {
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(width)
        ctx.addPath(path)
        ctx.strokePath()
    }
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 30 * scale, color: color(0x000000, 0.31))
    fill(face, color(0x101219))
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(face); ctx.clip()
    let charcoal = gradient([color(0x343943),color(0x181c24),color(0x080a0f),color(0x141720)],
                            [0,0.38,0.81,1])
    ctx.drawLinearGradient(charcoal, start: CGPoint(x: 288, y: 929), end: CGPoint(x: 681, y: 80),
                           options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
    let satin = gradient([color(0xe5efff,0.1),color(0xaecbff,0)], [0,1])
    ctx.drawRadialGradient(satin, startCenter: CGPoint(x: 317, y: 1050), startRadius: 0,
                           endCenter: CGPoint(x: 317, y: 1050), endRadius: 549, options: [])
    if pixels >= 64 {
        stroke(face, color(0xe9efff, 0.17), 6)
        stroke(outline(inset: 105), color(0x0a0c12, 0.44), 3)
    }

    let mark = stripes(size: pixels)
    if pixels >= 64 {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8*scale), blur: 23*scale, color: color(0,0.66))
        fill(stripes(size: pixels, dy: -5), color(0x748d17))
        ctx.restoreGState()
    }
    ctx.addPath(mark); ctx.clip()
    let enamel = gradient([color(0xb8eb1f), color(0xd4ff34), color(0xe2ff60)], [0,0.53,1])
    ctx.drawLinearGradient(enamel, start: CGPoint(x: 725,y: 301), end: CGPoint(x: 301,y: 706),
                           options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
    if pixels >= 128 { stroke(mark, color(0xf9ffaf,0.34), 4) }
    ctx.restoreGState()
    return ctx.makeImage()!
}

let files = FileManager.default
let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
try files.createDirectory(at: directory, withIntermediateDirectories: true)
defer { try? files.removeItem(at: directory) }
for points in [16,32,128,256,512] {
    for density in 1...2 {
        let suffix = density == 1 ? "" : "@2x"
        let url = directory.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, drawIcon(pixels: points*density), nil)
        precondition(CGImageDestinationFinalize(destination))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", directory.path, "-o", "assets/Apex.icns"]
try iconutil.run()
iconutil.waitUntilExit()
if iconutil.terminationStatus != 0 { throw CocoaError(.fileWriteUnknown) }
