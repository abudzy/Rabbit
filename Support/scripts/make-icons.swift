// Generates every Rabbit icon from one source image (Support/Art/rabbit-source.png):
//
//   1. Traces the black rabbit silhouette into a smooth vector outline (marching squares on
//      the anti-aliased edge, simplified, then fitted with smooth curves).
//   2. Draws everything else from that vector, so it's sharp at every size:
//        Support/Art/rabbit.svg              black logo (vector)
//        Support/Art/rabbit-green.svg        phosphor-green logo (vector)
//        Support/Art/rabbit-icon.png         the app icon, 1024x1024
//        Support/Art/rabbit-icon-256.png     the app icon for the README
//        Support/Art/social-preview.png      1280x640 image for GitHub's social preview
//        Support/Resources/MenuBarIcon.pdf   vector menu bar icon (template image)
//        build/AppIcon.iconset/      every app-icon size, for iconutil
//
// Run through Support/scripts/make-icons.sh, which compiles this and builds Support/Resources/AppIcon.icns.

import AppKit
import CoreText
import Foundation

let phosphor = CGColor(srgbRed: 0.24, green: 1.0, blue: 0.42, alpha: 1.0)

// MARK: - Load the source as a darkness map (0 = white paper, 1 = black ink)

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write("usage: make-icons <repo root>\n".data(using: .utf8)!)
    exit(1)
}
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let sourceURL = root.appendingPathComponent("Support/Art/rabbit-source.png")

guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fatalError("can't read \(sourceURL.path)")
}
let width = image.width, height = image.height
var gray = [UInt8](repeating: 255, count: width * height)
gray.withUnsafeMutableBytes { buffer in
    let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                            bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
}

// Padded grid (1px of white all round) so every outline closes.
let gridW = width + 2, gridH = height + 2
var ink = [Float](repeating: 0, count: gridW * gridH)
for y in 0..<height {
    for x in 0..<width {
        // A bitmap context's memory holds the top row first, same as the grid (y down).
        let value = Float(gray[y * width + x]) / 255
        ink[(y + 1) * gridW + (x + 1)] = 1 - value
    }
}
@inline(__always) func v(_ x: Int, _ y: Int) -> Float { ink[y * gridW + x] }

// MARK: - Marching squares at the 50% ink level

let iso: Float = 0.5
func horizontalID(_ x: Int, _ y: Int) -> Int { (y * gridW + x) * 2 }
func verticalID(_ x: Int, _ y: Int) -> Int { (y * gridW + x) * 2 + 1 }
var crossing: [Int: CGPoint] = [:]
var neighbours: [Int: [Int]] = [:]

func point(onEdge id: Int) -> CGPoint {
    if let p = crossing[id] { return p }
    let cell = id / 2, x = cell % gridW, y = cell / gridW
    let p: CGPoint
    if id % 2 == 0 {
        let a = v(x, y), b = v(x + 1, y)
        p = CGPoint(x: Double(x) + Double((iso - a) / (b - a)), y: Double(y))
    } else {
        let a = v(x, y), b = v(x, y + 1)
        p = CGPoint(x: Double(x), y: Double(y) + Double((iso - a) / (b - a)))
    }
    crossing[id] = p
    return p
}

func link(_ a: Int, _ b: Int) {
    _ = point(onEdge: a); _ = point(onEdge: b)
    neighbours[a, default: []].append(b)
    neighbours[b, default: []].append(a)
}

for y in 0..<(gridH - 1) {
    for x in 0..<(gridW - 1) {
        let tl = v(x, y) >= iso, tr = v(x + 1, y) >= iso
        let br = v(x + 1, y + 1) >= iso, bl = v(x, y + 1) >= iso
        let index = (tl ? 8 : 0) | (tr ? 4 : 0) | (br ? 2 : 0) | (bl ? 1 : 0)
        if index == 0 || index == 15 { continue }
        let top = horizontalID(x, y), bottom = horizontalID(x, y + 1)
        let left = verticalID(x, y), right = verticalID(x + 1, y)
        let centreInside = (v(x, y) + v(x + 1, y) + v(x + 1, y + 1) + v(x, y + 1)) / 4 >= iso
        switch index {
        case 1, 14: link(left, bottom)
        case 2, 13: link(bottom, right)
        case 3, 12: link(left, right)
        case 4, 11: link(top, right)
        case 6, 9: link(top, bottom)
        case 7, 8: link(left, top)
        case 5:  // tr + bl inside
            if centreInside { link(left, top); link(bottom, right) } else { link(top, right); link(left, bottom) }
        case 10: // tl + br inside
            if centreInside { link(top, right); link(left, bottom) } else { link(left, top); link(bottom, right) }
        default: break
        }
    }
}

// Walk the crossings into closed loops.
var visited = Set<Int>()
var loops: [[CGPoint]] = []
// Sorted: dictionary order changes from run to run, and so would the traced outline.
for start in neighbours.keys.sorted() where !visited.contains(start) {
    var loop: [CGPoint] = []
    var previous = -1, current = start
    while !visited.contains(current) {
        visited.insert(current)
        let p = crossing[current]!
        loop.append(CGPoint(x: p.x - 1, y: p.y - 1))   // back to unpadded pixel coordinates
        let next = neighbours[current]!.first { $0 != previous && !visited.contains($0) }
        guard let next else { break }
        previous = current
        current = next
    }
    if loop.count > 2 { loops.append(loop) }
}

func area(_ loop: [CGPoint]) -> Double {
    var sum = 0.0
    for i in loop.indices {
        let a = loop[i], b = loop[(i + 1) % loop.count]
        sum += Double(a.x * b.y - b.x * a.y)
    }
    return abs(sum) / 2
}
// Drop specks of texture; keep the rabbit (and any holes in it).
loops = loops.filter { area($0) > 400 }
guard !loops.isEmpty else { fatalError("no silhouette found") }

// MARK: - Simplify and fit smooth curves

func simplify(_ points: [CGPoint], epsilon: Double) -> [CGPoint] {
    guard points.count > 2 else { return points }
    let a = points.first!, b = points.last!
    let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
    let length = max(hypot(dx, dy), 1e-9)
    var farthest = 0, distance = 0.0
    for i in 1..<(points.count - 1) {
        let p = points[i]
        let d = abs(dy * Double(p.x - a.x) - dx * Double(p.y - a.y)) / length
        if d > distance { distance = d; farthest = i }
    }
    if distance <= epsilon { return [a, b] }
    let left = simplify(Array(points[...farthest]), epsilon: epsilon)
    let right = simplify(Array(points[farthest...]), epsilon: epsilon)
    return left.dropLast() + right
}

struct Curve { var start: CGPoint; var segments: [(CGPoint, CGPoint, CGPoint)] }

/// Closed Catmull-Rom spline through the simplified points, as cubic Béziers.
func smooth(_ loop: [CGPoint]) -> Curve {
    // Split the loop at its farthest point from the start so simplification has two anchors.
    let start = loop[0]
    let far = loop.indices.max { hypot(loop[$0].x - start.x, loop[$0].y - start.y) < hypot(loop[$1].x - start.x, loop[$1].y - start.y) }!
    let first = simplify(Array(loop[...far]), epsilon: 1.1)
    let second = simplify(Array(loop[far...]) + [start], epsilon: 1.1)
    let p = Array(first.dropLast() + second.dropLast())
    let n = p.count
    var segments: [(CGPoint, CGPoint, CGPoint)] = []
    for i in 0..<n {
        let p0 = p[(i - 1 + n) % n], p1 = p[i], p2 = p[(i + 1) % n], p3 = p[(i + 2) % n]
        let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
        let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
        segments.append((c1, c2, p2))
    }
    return Curve(start: p[0], segments: segments)
}

let curves = loops.map(smooth)

// Bounding box of the artwork, in source pixels (y down).
var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
for loop in loops {
    for p in loop {
        minX = min(minX, p.x); maxX = max(maxX, p.x)
        minY = min(minY, p.y); maxY = max(maxY, p.y)
    }
}
let artWidth = maxX - minX, artHeight = maxY - minY
let aspect = artWidth / artHeight

/// The rabbit as a CGPath scaled into `rect` (y up, CoreGraphics convention), keeping its shape.
func rabbitPath(in rect: CGRect) -> CGPath {
    let scale = min(rect.width / artWidth, rect.height / artHeight)
    let offsetX = rect.midX - artWidth * scale / 2
    let offsetY = rect.midY - artHeight * scale / 2
    func map(_ p: CGPoint) -> CGPoint {
        CGPoint(x: offsetX + (p.x - minX) * scale, y: offsetY + (maxY - p.y) * scale)
    }
    let path = CGMutablePath()
    for curve in curves {
        path.move(to: map(curve.start))
        for (c1, c2, end) in curve.segments {
            path.addCurve(to: map(end), control1: map(c1), control2: map(c2))
        }
        path.closeSubpath()
    }
    return path
}

// MARK: - SVG

func svg(fill: String) -> String {
    let pad = 24.0
    var d = ""
    func f(_ x: Double) -> String { String(format: "%.2f", x) }
    func pt(_ p: CGPoint) -> String { "\(f(p.x - minX + pad)) \(f(p.y - minY + pad))" }
    for curve in curves {
        d += "M\(pt(curve.start))"
        for (c1, c2, end) in curve.segments { d += "C\(pt(c1)) \(pt(c2)) \(pt(end))" }
        d += "Z"
    }
    return """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(f(artWidth + pad * 2)) \(f(artHeight + pad * 2))">
      <title>Rabbit</title>
      <path fill="\(fill)" fill-rule="evenodd" d="\(d)"/>
    </svg>

    """
}

func write(_ text: String, to relative: String) {
    let url = root.appendingPathComponent(relative)
    try! text.write(to: url, atomically: true, encoding: .utf8)
    print("wrote \(relative)")
}

write(svg(fill: "#000000"), to: "Support/Art/rabbit.svg")
write(svg(fill: "#3DFF6B"), to: "Support/Art/rabbit-green.svg")

// MARK: - Raster helpers

func makeContext(_ w: Int, _ h: Int) -> CGContext {
    let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.setShouldAntialias(true)
    return context
}

func savePNG(_ context: CGContext, to relative: String) {
    let url = root.appendingPathComponent(relative)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
    print("wrote \(relative)")
}

/// Fills the rabbit with a phosphor glow: a soft halo first, then the crisp shape on top.
func drawGlowingRabbit(_ context: CGContext, in rect: CGRect, glow: CGFloat) {
    let path = rabbitPath(in: rect)
    context.saveGState()
    context.setShadow(offset: .zero, blur: glow, color: phosphor.copy(alpha: 0.75))
    context.addPath(path)
    context.setFillColor(phosphor)
    context.fillPath(using: .evenOdd)
    context.restoreGState()
    context.addPath(path)
    context.setFillColor(phosphor)
    context.fillPath(using: .evenOdd)
}

/// Faint horizontal CRT scanlines across `rect`.
func drawScanlines(_ context: CGContext, in rect: CGRect, spacing: CGFloat, alpha: CGFloat) {
    context.setFillColor(CGColor(gray: 1, alpha: alpha))
    var y = rect.minY
    while y < rect.maxY {
        context.fill(CGRect(x: rect.minX, y: y, width: rect.width, height: spacing / 3))
        y += spacing
    }
}

// MARK: - App icon (macOS layout: 824x824 rounded square centred on a 1024 canvas)

func drawAppIcon(size: Int) -> CGContext {
    let context = makeContext(size, size)
    let s = CGFloat(size) / 1024
    let plate = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let shape = CGPath(roundedRect: plate, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)

    // Soft drop shadow under the plate, like other macOS icons.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 28 * s, color: CGColor(gray: 0, alpha: 0.45))
    context.addPath(shape)
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.fillPath()
    context.restoreGState()

    // Plate: near-black with a hint of green at the top, plus scanlines.
    context.saveGState()
    context.addPath(shape)
    context.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [CGColor(srgbRed: 0.07, green: 0.11, blue: 0.08, alpha: 1),
                                       CGColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 1)] as CFArray,
                              locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: plate.maxY), end: CGPoint(x: 0, y: plate.minY), options: [])
    if size >= 128 {
        drawScanlines(context, in: plate, spacing: 9 * s, alpha: 0.035)
    }
    drawGlowingRabbit(context, in: plate.insetBy(dx: 120 * s, dy: 120 * s), glow: max(2, 34 * s))
    context.restoreGState()
    return context
}

savePNG(drawAppIcon(size: 1024), to: "Support/Art/rabbit-icon.png")
savePNG(drawAppIcon(size: 256), to: "Support/Art/rabbit-icon-256.png")

let iconset = "build/AppIcon.iconset"
try? FileManager.default.createDirectory(at: root.appendingPathComponent(iconset), withIntermediateDirectories: true)
for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for scale in scales {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        savePNG(drawAppIcon(size: points * scale), to: "\(iconset)/\(name)")
    }
}

// MARK: - Menu bar icon: a vector PDF template image (macOS tints it for light/dark menu bars)

let menuHeight: CGFloat = 16
var menuBox = CGRect(x: 0, y: 0, width: (menuHeight * aspect).rounded(.up) + 2, height: menuHeight)
let pdfURL = root.appendingPathComponent("Support/Resources/MenuBarIcon.pdf")
let pdf = CGContext(pdfURL as CFURL, mediaBox: &menuBox, nil)!
pdf.beginPDFPage(nil)
pdf.addPath(rabbitPath(in: menuBox.insetBy(dx: 1, dy: 1)))
pdf.setFillColor(CGColor(gray: 0, alpha: 1))
pdf.fillPath(using: .evenOdd)
pdf.endPDFPage()
pdf.closePDF()
print("wrote Support/Resources/MenuBarIcon.pdf (\(Int(menuBox.width))x\(Int(menuBox.height)) pt)")

// MARK: - GitHub social preview (1280x640)

do {
    let w = 1280, h = 640
    let context = makeContext(w, h)
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: w, height: h))
    drawScanlines(context, in: CGRect(x: 0, y: 0, width: w, height: h), spacing: 6, alpha: 0.03)
    drawGlowingRabbit(context, in: CGRect(x: 90, y: 200, width: 420, height: 240), glow: 30)

    func draw(_ text: String, font: String, size: CGFloat, color: CGColor, at point: CGPoint) {
        let ctFont = CTFontCreateWithName(font as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        context.textPosition = point
        CTLineDraw(line, context)
    }
    context.saveGState()
    context.setShadow(offset: .zero, blur: 18, color: phosphor.copy(alpha: 0.6))
    draw("Rabbit", font: "Menlo-Bold", size: 120, color: phosphor, at: CGPoint(x: 580, y: 330))
    context.restoreGState()
    draw("Security-first drop-down", font: "Menlo-Regular", size: 34, color: phosphor.copy(alpha: 0.85)!, at: CGPoint(x: 584, y: 262))
    draw("terminal for macOS", font: "Menlo-Regular", size: 34, color: phosphor.copy(alpha: 0.85)!, at: CGPoint(x: 584, y: 218))
    savePNG(context, to: "Support/Art/social-preview.png")
}

print("traced \(curves.count) outline(s), \(curves.reduce(0) { $0 + $1.segments.count }) curve segments; artwork aspect \(String(format: "%.2f", aspect)):1")
