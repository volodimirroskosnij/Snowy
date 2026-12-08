import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func gradient(_ colors: [CGColor], _ locations: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)!
}

func icon(_ c: CGContext, size: CGFloat) {
    c.scaleBy(x: size / 1024, y: size / 1024)
    let box = CGRect(x: 118, y: 100, width: 788, height: 788)
    let shape = CGPath(roundedRect: box, cornerWidth: 198, cornerHeight: 198, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: 29), blur: 40, color: color(0x071c38, 0.38))
    c.setFillColor(color(0x1b68ad))
    c.addPath(shape)
    c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(shape)
    c.clip()
    c.drawLinearGradient(
        gradient([color(0xc9f2ff), color(0x77c1ee), color(0x459fdc), color(0x165ca3)], [0, 0.45, 0.51, 1]),
        start: CGPoint(x: 512, y: 100),
        end: CGPoint(x: 512, y: 888),
        options: []
    )
    c.setFillColor(color(0xffffff, 0.38))
    c.move(to: CGPoint(x: 140, y: 377))
    c.addQuadCurve(to: CGPoint(x: 884, y: 377), control: CGPoint(x: 512, y: 130))
    c.addLine(to: CGPoint(x: 884, y: 108))
    c.addLine(to: CGPoint(x: 140, y: 108))
    c.closePath()
    c.fillPath()
    c.restoreGState()

    c.addPath(shape)
    c.setStrokeColor(color(0x226ea8, 0.84))
    c.setLineWidth(10)
    c.strokePath()

    c.setStrokeColor(color(0xffffff))
    c.setLineWidth(38)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    for ray in 0..<6 {
        c.saveGState()
        c.translateBy(x: 512, y: 497)
        c.rotate(by: CGFloat(ray) * .pi / 3)
        c.move(to: .zero)
        c.addLine(to: CGPoint(x: 0, y: -265))
        c.move(to: CGPoint(x: -84, y: -221))
        c.addLine(to: CGPoint(x: 0, y: -145))
        c.addLine(to: CGPoint(x: 84, y: -221))
        c.strokePath()
        c.restoreGState()
    }
}

func renderPNGData(_ width: Int, _ height: Int, scale: Int, draw: (CGContext) -> Void) throws -> Data {
    let context = CGContext(
        data: nil,
        width: width * scale,
        height: height * scale,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.translateBy(x: 0, y: CGFloat(height * scale))
    context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
    draw(context)
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil)!
    let density = 72 * scale
    CGImageDestinationAddImage(destination, context.makeImage()!, [
        kCGImagePropertyDPIWidth: density,
        kCGImagePropertyDPIHeight: density
    ] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return data as Data
}

func writeICNS(to url: URL) throws {
    let entries: [(type: String, size: Int, scale: Int)] = [
        ("icp4", 16, 1), ("ic11", 16, 2),
        ("icp5", 32, 1), ("ic12", 32, 2),
        ("ic07", 128, 1), ("ic13", 128, 2),
        ("ic08", 256, 1), ("ic14", 256, 2),
        ("ic09", 512, 1), ("ic10", 512, 2)
    ]
    var chunks = Data()
    for entry in entries {
        let png = try renderPNGData(entry.size, entry.size, scale: entry.scale) { icon($0, size: CGFloat(entry.size)) }
        let typeBytes = Data(entry.type.utf8)
        precondition(typeBytes.count == 4)
        var length = UInt32(8 + png.count).bigEndian
        chunks.append(typeBytes)
        withUnsafeBytes(of: &length) { chunks.append(contentsOf: $0) }
        chunks.append(png)
    }
    var icns = Data("icns".utf8)
    var totalLength = UInt32(8 + chunks.count).bigEndian
    withUnsafeBytes(of: &totalLength) { icns.append(contentsOf: $0) }
    icns.append(chunks)
    try icns.write(to: url)
}

let arguments = CommandLine.arguments
if arguments.count != 3 { fatalError("Usage: render-install-art.swift icns|icon output-path") }
let output = URL(fileURLWithPath: arguments[2])
switch arguments[1] {
case "icon":
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
            try renderPNGData(size, size, scale: scale) { icon($0, size: CGFloat(size)) }
                .write(to: output.appendingPathComponent(name))
        }
    }
case "icns":
    try writeICNS(to: output)
default:
    fatalError("Unknown artwork type")
}
