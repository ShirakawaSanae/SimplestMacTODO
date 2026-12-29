import AppKit
import CoreGraphics
import Foundation

func renderIconPNG(size: Int) throws -> Data {
    let s = CGFloat(size)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // macOS icon safe inset (~9.5% padding)
    let inset = s * 0.095
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = cardRect.width * 0.225

    // Soft ambient drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.025),
        blur: s * 0.055,
        color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.24)
    )
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.965, blue: 0.74, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to rounded icon body
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    // Subtle warm paper vertical gradient
    let gradientColors = [
        CGColor(srgbRed: 1.0, green: 0.980, blue: 0.815, alpha: 1.0),
        CGColor(srgbRed: 0.992, green: 0.941, blue: 0.655, alpha: 1.0),
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradientColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: cardRect.midX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.midX, y: cardRect.minY),
            options: []
        )
    }

    // Subtle top header strip (matching the floating window's drag header)
    let headerH = cardRect.height * 0.165
    let headerRect = CGRect(
        x: cardRect.minX,
        y: cardRect.maxY - headerH,
        width: cardRect.width,
        height: headerH
    )
    ctx.setFillColor(CGColor(srgbRed: 0.76, green: 0.64, blue: 0.20, alpha: 0.12))
    ctx.fill(headerRect)

    // Header separator hairline
    ctx.setFillColor(CGColor(srgbRed: 0.55, green: 0.45, blue: 0.12, alpha: 0.16))
    ctx.fill(CGRect(x: cardRect.minX, y: headerRect.minY, width: cardRect.width, height: max(1.0, s * 0.004)))

    // Subtle drag pill inside header
    let pillW = cardRect.width * 0.18
    let pillH = max(2.0, cardRect.height * 0.022)
    let pillRect = CGRect(
        x: cardRect.midX - pillW * 0.5,
        y: headerRect.midY - pillH * 0.5,
        width: pillW,
        height: pillH
    )
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH * 0.5, cornerHeight: pillH * 0.5, transform: nil)
    ctx.addPath(pillPath)
    ctx.setFillColor(CGColor(srgbRed: 0.45, green: 0.36, blue: 0.08, alpha: 0.24))
    ctx.fillPath()

    // Crisp horizontal ruled paper lines
    let lineCount = 5
    let padX = cardRect.width * 0.115
    let bodyTop = headerRect.minY
    let bodyHeight = bodyTop - cardRect.minY
    let step = bodyHeight / CGFloat(lineCount + 1)
    let lineThickness = max(1.0, s * 0.009)

    ctx.setStrokeColor(CGColor(srgbRed: 0.42, green: 0.34, blue: 0.10, alpha: 0.22))
    ctx.setLineWidth(lineThickness)
    ctx.setLineCap(.round)

    for i in 1...lineCount {
        let y = bodyTop - CGFloat(i) * step
        ctx.move(to: CGPoint(x: cardRect.minX + padX, y: y))
        ctx.addLine(to: CGPoint(x: cardRect.maxX - padX, y: y))
    }
    ctx.strokePath()

    // Subtle minimal ink strokes sitting above the top lines
    let strokeH = max(1.5, s * 0.032)
    let inkColor = CGColor(srgbRed: 0.22, green: 0.20, blue: 0.16, alpha: 0.78)
    let inkColorMuted = CGColor(srgbRed: 0.22, green: 0.20, blue: 0.16, alpha: 0.46)

    let y1 = bodyTop - step + s * 0.032
    let bar1 = CGRect(x: cardRect.minX + padX + s * 0.01, y: y1, width: cardRect.width * 0.48, height: strokeH * 1.15)
    ctx.addPath(CGPath(roundedRect: bar1, cornerWidth: bar1.height * 0.5, cornerHeight: bar1.height * 0.5, transform: nil))
    ctx.setFillColor(inkColor)
    ctx.fillPath()

    let y2 = bodyTop - step * 2 + s * 0.032
    let bar2 = CGRect(x: cardRect.minX + padX + s * 0.01, y: y2, width: cardRect.width * 0.62, height: strokeH * 0.85)
    ctx.addPath(CGPath(roundedRect: bar2, cornerWidth: bar2.height * 0.5, cornerHeight: bar2.height * 0.5, transform: nil))
    ctx.setFillColor(inkColorMuted)
    ctx.fillPath()

    let y3 = bodyTop - step * 3 + s * 0.032
    let bar3 = CGRect(x: cardRect.minX + padX + s * 0.01, y: y3, width: cardRect.width * 0.34, height: strokeH * 0.85)
    ctx.addPath(CGPath(roundedRect: bar3, cornerWidth: bar3.height * 0.5, cornerHeight: bar3.height * 0.5, transform: nil))
    ctx.setFillColor(inkColorMuted)
    ctx.fillPath()

    // Subtle inner rim highlight
    ctx.restoreGState()
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(srgbRed: 0.55, green: 0.44, blue: 0.12, alpha: 0.18))
    ctx.setLineWidth(max(1.0, s * 0.005))
    ctx.strokePath()

    guard let image = ctx.makeImage() else {
        throw NSError(domain: "IconGen", code: 2)
    }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    return pngData
}

func appendUInt32BE(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

func appendUInt16LE(_ value: UInt16, to data: inout Data) {
    var le = value.littleEndian
    withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
}

func appendUInt32LE(_ value: UInt32, to data: inout Data) {
    var le = value.littleEndian
    withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
}

func writeICO(to outputURL: URL) throws {
    let sizes = [16, 32, 48, 64, 128, 256]
    var images: [(Int, Data)] = []
    for px in sizes {
        images.append((px, try renderIconPNG(size: px)))
    }

    var ico = Data()
    // ICONDIR header (6 bytes)
    appendUInt16LE(0, to: &ico)                  // Reserved
    appendUInt16LE(1, to: &ico)                  // Type: 1 = ICO
    appendUInt16LE(UInt16(images.count), to: &ico)

    var dataOffset = UInt32(6 + images.count * 16)
    for (px, png) in images {
        let dimByte: UInt8 = px >= 256 ? 0 : UInt8(px)
        ico.append(dimByte)                      // Width (0 means 256)
        ico.append(dimByte)                      // Height (0 means 256)
        ico.append(0)                            // Color count
        ico.append(0)                            // Reserved
        appendUInt16LE(1, to: &ico)              // Color planes
        appendUInt16LE(32, to: &ico)             // Bits per pixel
        appendUInt32LE(UInt32(png.count), to: &ico)
        appendUInt32LE(dataOffset, to: &ico)
        dataOffset += UInt32(png.count)
    }
    for (_, png) in images {
        ico.append(png)
    }

    try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try ico.write(to: outputURL, options: .atomic)
    print("Generated \(outputURL.path) (\(ico.count) bytes)")
}

guard CommandLine.arguments.count == 2 || (CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--ico") else {
    fputs("Usage: generate_icon.swift [--ico] <output_path>\n", stderr)
    exit(1)
}

if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--ico" {
    try writeICO(to: URL(fileURLWithPath: CommandLine.arguments[2]))
    exit(0)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

// Standard modern macOS PNG-encoded ICNS entries
let entries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024),
]

var renderedCache: [Int: Data] = [:]
var body = Data()

for (osType, px) in entries {
    let pngData: Data
    if let cached = renderedCache[px] {
        pngData = cached
    } else {
        pngData = try renderIconPNG(size: px)
        renderedCache[px] = pngData
    }
    body.append(contentsOf: osType.utf8)
    appendUInt32BE(UInt32(8 + pngData.count), to: &body)
    body.append(pngData)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
appendUInt32BE(UInt32(8 + body.count), to: &icns)
icns.append(body)

try icns.write(to: outputURL, options: .atomic)
print("Generated \(outputURL.path) (\(icns.count) bytes)")
