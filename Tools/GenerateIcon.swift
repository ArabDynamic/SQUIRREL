import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Exact 44x40 LED Dot-Matrix Squirrel holding an Acorn inside a Matte-Black Beveled macOS Squircle
// Matching the user's official SQUIRREL logo design (with crisp dark separation groove between tail & curved back):
//   '.' = off
//   '1' = soft silver contour dot (0.44)
//   '2' = medium silver-white dot (0.73)
//   '#' = pure glowing white dot  (0.98)
let squirrelDotGrid: [String] = [
    "............................................",
    "............12#######21.....................",
    ".........12#############21..................",
    ".......12#################21................",
    "......2#####################2........1......",
    ".....2#######################1...1..12......",
    "....2########################2...#1.2#1.....",
    "...2########21..1#############..1##.2##.....",
    "...########1.....1############..2##1###2....",
    "...#######1.......############..########2...",
    "...2#####2........############.2#########2..",
    "...1####1.........############.###########2.",
    "....2##1..........###########2.#####..####1.",
    ".....11...........###########..#####..####2.",
    ".................2##########2.1###########2.",
    "................2###########..###########2..",
    "...............2###########1.2###########...",
    "..............2###########2.2#########21....",
    ".............2###########2.2#########2......",
    "............2###########2.2###########21....",
    "...........2###########1.2#####..#######2...",
    "..........2###########1.2######...#######2..",
    ".........2###########1.2#######....2###.##2.",
    "........1###########1.2########.12..###.2##1",
    "........2##########2.2#########.##2..11.2##2",
    "........###########1.##########.###2...2###2",
    "........###########.2#########1.####...####1",
    "........2#########2.##########..####...###2.",
    "........1#########1.##########..####...2#2..",
    ".........2########..#########2..###2....1...",
    ".........1########..#########1..###1........",
    "..........2#######..#########..2##2.........",
    "...........2######1.#########..###1.........",
    "............12#####.#########..##2..........",
    "..............12###1.########.2##1..........",
    "................1221.########.##21121.......",
    ".....................###########..2##2......",
    ".....................1##########21111.......",
    "............................................",
    "............................................"
]

func makeContinuousSquirclePath(in rect: CGRect, cornerRadius: CGFloat) -> CGPath {
    let bz = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
    let path = CGMutablePath()
    var points = [NSPoint](repeating: .zero, count: 3)
    for i in 0..<bz.elementCount {
        let type = bz.element(at: i, associatedPoints: &points)
        switch type {
        case .moveTo:
            path.move(to: points[0])
        case .lineTo:
            path.addLine(to: points[0])
        case .curveTo, .cubicCurveTo:
            path.addCurve(to: points[2], control1: points[0], control2: points[1])
        case .quadraticCurveTo:
            path.addQuadCurve(to: points[1], control: points[0])
        case .closePath:
            path.closeSubpath()
        @unknown default:
            break
        }
    }
    return path
}

func renderSquirrelIcon(size: Int) -> CGImage? {
    let s = CGFloat(size)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * 0.096
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = cardRect.width * 0.228
    let squirclePath = makeContinuousSquirclePath(in: cardRect, cornerRadius: corner)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.036,
        color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.34)
    )
    ctx.addPath(squirclePath)
    ctx.setFillColor(CGColor(srgbRed: 0.04, green: 0.04, blue: 0.045, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let bgColors = [
        CGColor(srgbRed: 0.125, green: 0.128, blue: 0.135, alpha: 1.0),
        CGColor(srgbRed: 0.062, green: 0.063, blue: 0.068, alpha: 1.0),
        CGColor(srgbRed: 0.030, green: 0.031, blue: 0.034, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.48, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: s * 0.5, y: cardRect.maxY),
            end: CGPoint(x: s * 0.5, y: cardRect.minY),
            options: []
        )
    }

    let sheenColors = [
        CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.055),
        CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let rGrad = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            rGrad,
            startCenter: CGPoint(x: s * 0.50, y: cardRect.maxY - cardRect.height * 0.22),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.50, y: cardRect.maxY - cardRect.height * 0.22),
            endRadius: cardRect.width * 0.62,
            options: []
        )
    }

    let rimInset = max(1.0, s * 0.004)
    let innerPath = makeContinuousSquirclePath(
        in: cardRect.insetBy(dx: rimInset, dy: rimInset),
        cornerRadius: corner - rimInset
    )
    ctx.addPath(innerPath)
    ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.09))
    ctx.setLineWidth(max(1.0, s * 0.006))
    ctx.strokePath()

    let rows = squirrelDotGrid.count
    let cols = squirrelDotGrid[0].count
    let artW = cardRect.width * 0.67
    let step = artW / CGFloat(cols)
    let artH = step * CGFloat(rows)
    let startX = cardRect.midX - artW * 0.50
    let startYTop = cardRect.midY + artH * 0.49
    let dotRadius = step * 0.37

    for (rIdx, rowStr) in squirrelDotGrid.enumerated() {
        for (cIdx, ch) in rowStr.enumerated() {
            let intensity: CGFloat
            switch ch {
            case "#": intensity = 0.98
            case "2": intensity = 0.73
            case "1": intensity = 0.44
            default:  intensity = 0.0
            }
            if intensity <= 0 { continue }

            let cx = startX + (CGFloat(cIdx) + 0.5) * step
            let cy = startYTop - (CGFloat(rIdx) + 0.5) * step
            let dotRect = CGRect(x: cx - dotRadius, y: cy - dotRadius, width: dotRadius * 2, height: dotRadius * 2)

            if size >= 128 && intensity > 0.9 {
                let glowRect = dotRect.insetBy(dx: -dotRadius * 0.26, dy: -dotRadius * 0.26)
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.10))
                ctx.fillEllipse(in: glowRect)
            }

            ctx.setFillColor(CGColor(srgbRed: intensity, green: intensity, blue: min(1.0, intensity + 0.015), alpha: 1.0))
            ctx.fillEllipse(in: dotRect)
        }
    }

    ctx.restoreGState()
    return ctx.makeImage()
}

func encodePNGData(_ image: CGImage) throws -> Data {
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    return data as Data
}

func appendUInt32BE(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

// Build native Apple ICNS binary container directly from PNG chunks (16px..1024px)
func writeNativeICNS(to url: URL) throws {
    let chunkSpecs: [(String, Int)] = [
        ("icp4", 16),
        ("icp5", 32),
        ("icp6", 64),
        ("ic07", 128),
        ("ic08", 256),
        ("ic09", 512),
        ("ic10", 1024),
        ("ic11", 32),
        ("ic12", 64),
        ("ic13", 512),
        ("ic14", 1024)
    ]

    var chunksData = Data()
    var pngCache: [Int: Data] = [:]

    for (ostype, px) in chunkSpecs {
        let png: Data
        if let cached = pngCache[px] {
            png = cached
        } else {
            guard let cg = renderSquirrelIcon(size: px) else { continue }
            let encoded = try encodePNGData(cg)
            pngCache[px] = encoded
            png = encoded
        }

        chunksData.append(contentsOf: ostype.utf8)
        appendUInt32BE(UInt32(8 + png.count), to: &chunksData)
        chunksData.append(png)
    }

    var icns = Data()
    icns.append(contentsOf: "icns".utf8)
    appendUInt32BE(UInt32(8 + chunksData.count), to: &icns)
    icns.append(chunksData)
    try icns.write(to: url, options: .atomic)
}

func renderHeaderSilhouetteLogo(size: Int) -> CGImage? {
    let s = CGFloat(size)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    var minR = squirrelDotGrid.count, maxR = 0
    var minC = squirrelDotGrid[0].count, maxC = 0
    for (r, row) in squirrelDotGrid.enumerated() {
        for (c, ch) in row.enumerated() where ch != "." {
            minR = min(minR, r); maxR = max(maxR, r)
            minC = min(minC, c); maxC = max(maxC, c)
        }
    }
    let spanCols = CGFloat(max(1, maxC - minC + 1))
    let spanRows = CGFloat(max(1, maxR - minR + 1))
    let pad = s * 0.04
    let usable = s - pad * 2.0
    let step = min(usable / spanCols, usable / spanRows)
    let artW = step * spanCols
    let artH = step * spanRows
    let startX = (s - artW) * 0.5
    let startYTop = s - (s - artH) * 0.5
    let dotRadius = step * 0.43

    for r in minR...maxR {
        let rowChars = Array(squirrelDotGrid[r])
        for c in minC...maxC {
            let ch = rowChars[c]
            if ch == "." { continue }
            let alpha: CGFloat = (ch == "#") ? 1.0 : ((ch == "2") ? 0.88 : 0.65)
            let cx = startX + (CGFloat(c - minC) + 0.5) * step
            let cy = startYTop - (CGFloat(r - minR) + 0.5) * step
            let dotRect = CGRect(x: cx - dotRadius, y: cy - dotRadius, width: dotRadius * 2, height: dotRadius * 2)
            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: alpha))
            ctx.fillEllipse(in: dotRect)
        }
    }
    return ctx.makeImage()
}

let outRoot = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources")

try FileManager.default.createDirectory(at: outRoot, withIntermediateDirectories: true)
try writeNativeICNS(to: outRoot.appendingPathComponent("SQUIRREL.icns"))

if let hero = renderSquirrelIcon(size: 512) {
    let png = try encodePNGData(hero)
    try png.write(to: outRoot.appendingPathComponent("SQUIRREL_Logo.png"), options: .atomic)
}
if let headerSil = renderHeaderSilhouetteLogo(size: 128) {
    let png = try encodePNGData(headerSil)
    try png.write(to: outRoot.appendingPathComponent("SQUIRREL_HeaderLogo.png"), options: .atomic)
}
print("Generated native SQUIRREL.icns, SQUIRREL_Logo.png, and SQUIRREL_HeaderLogo.png in \(outRoot.path)")
