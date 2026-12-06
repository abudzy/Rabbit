import AppKit
import CoreImage

/// The CRT look of splash #14, laid over the splash's own text: a phosphor bloom around the
/// rabbit and caption, fine scanlines across them, and a faint flicker in the rabbit's
/// brightness. It's a picture over the terminal that ignores the mouse and shows nothing a
/// program can reach; TerminalSession moves it with the splash lines and removes it once
/// they're gone. Effects are scaled from the mockup's 8 × 16 pt cells.
final class SplashGlow: NSView {
    private let plan: Splash.Plan
    private let font: NSFont
    private let content = CALayer()
    private var built: (cell: CGSize, scale: CGFloat)?

    init(plan: Splash.Plan, font: NSFont) {
        self.plan = plan
        self.font = font
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(content)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Room around the lines for the bloom to fade out in, for cells `cell` tall.
    static func padding(cell: CGSize) -> CGFloat { (cell.height / 16 * 5 * 3).rounded(.up) }

    /// Puts the effects over the splash lines, whose top-left corner is at `origin` in the
    /// superview, clipped to the superview.
    func place(origin: CGPoint, cell: CGSize) {
        guard let superview else { return }
        let pad = Self.padding(cell: cell)
        let wanted = CGRect(x: origin.x - pad, y: origin.y - pad,
                            width: CGFloat(plan.canvas.width) * cell.width + 2 * pad,
                            height: CGFloat(plan.canvas.lines.count) * cell.height + 2 * pad)
        let shown = wanted.intersection(superview.bounds)
        guard !shown.isNull, !shown.isEmpty else { isHidden = true; return }
        frame = shown
        isHidden = false
        let scale = window?.backingScaleFactor ?? 2
        if built?.cell != cell || built?.scale != scale { build(cell: cell, scale: scale) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.frame = CGRect(x: wanted.minX - shown.minX, y: wanted.minY - shown.minY,
                               width: wanted.width, height: wanted.height)
        CATransaction.commit()
    }

    private func build(cell: CGSize, scale: CGFloat) {
        built = (cell, scale)
        content.sublayers?.forEach { $0.removeFromSuperlayer() }
        let art = Self.render(plan: plan, font: font, cell: cell, scale: scale)
        let size = CGSize(width: CGFloat(art.width) / scale, height: CGFloat(art.height) / scale)
        func image(_ image: CGImage?) -> CALayer {
            let layer = CALayer()
            layer.frame = CGRect(origin: .zero, size: size)
            layer.contents = image
            layer.contentsScale = scale
            return layer
        }
        // Bloom: a blurred copy of the splash added on top, as the mockup does (75%).
        let rabbitGlow = image(art.rabbitGlow), captionGlow = image(art.captionGlow)
        for glow in [rabbitGlow, captionGlow] {
            glow.compositingFilter = CIFilter(name: "CIAdditionCompositing")
            glow.opacity = 0.75
            content.addSublayer(glow)
        }
        // Flicker: the rabbit (and its bloom) dims by up to 15%, 12 times a second.
        let dim = CALayer()
        dim.frame = rabbitGlow.frame
        dim.backgroundColor = .black
        dim.opacity = 0
        dim.mask = image(art.rabbitMask)
        content.addSublayer(dim)
        // Scanlines: a 30% dark line every 3 of the mockup's pixels, only where something's lit.
        let scan = image(art.scanlines)
        scan.mask = image(art.litMask)
        content.addSublayer(scan)

        guard plan.artRows > 0, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        var seed: UInt64 = 0x5241_4242_4954
        let levels = (0..<60).map { _ -> Float in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return 0.85 + 0.15 * Float(seed >> 40) / Float(1 << 24)
        }
        func flicker(_ values: [Float]) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = values
            animation.calculationMode = .discrete
            animation.duration = Double(values.count) / 12
            animation.repeatCount = .infinity
            animation.isRemovedOnCompletion = false
            return animation
        }
        dim.add(flicker(levels.map { 1 - $0 }), forKey: "flicker")
        rabbitGlow.add(flicker(levels.map { 0.75 * $0 }), forKey: "flicker")
    }

    // MARK: Drawing

    struct Art {
        let width: Int, height: Int
        let rabbitGlow: CGImage?, captionGlow: CGImage?, rabbitMask: CGImage?, litMask: CGImage?, scanlines: CGImage?
    }

    /// The effect images for `plan`, in device pixels, the lines' top-left corner `padding` in.
    static func render(plan: Splash.Plan, font: NSFont, cell: CGSize, scale: CGFloat) -> Art {
        let pad = padding(cell: cell)
        let width = Int(((CGFloat(plan.canvas.width) * cell.width + 2 * pad) * scale).rounded(.up))
        let height = Int(((CGFloat(plan.canvas.lines.count) * cell.height + 2 * pad) * scale).rounded(.up))
        let rabbit = sharp(plan: plan, lines: 0..<plan.artRows, font: font, cell: cell, scale: scale, pad: pad, size: (width, height))
        let caption = sharp(plan: plan, lines: plan.artRows..<plan.canvas.lines.count, font: font, cell: cell,
                            scale: scale, pad: pad, size: (width, height))
        let sigma = cell.height / 16 * 5 * scale
        let rabbitGlow = rabbit.flatMap { blur($0, sigma: sigma) }
        let captionGlow = caption.flatMap { blur($0, sigma: sigma) }
        let lit = bitmap(width, height) { context in
            for image in [rabbit, caption, rabbitGlow, captionGlow].compactMap({ $0 }) {
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        let period = max(2, Int((cell.height / 16 * 3 * scale).rounded()))
        let line = max(1, Int((cell.height / 16 * scale).rounded()))
        let scanlines = bitmap(width, height) { context in
            context.setFillColor(CGColor(gray: 0, alpha: 0.3))
            var y = 0
            while y < height {
                context.fill(CGRect(x: 0, y: height - y - line, width: width, height: line))
                y += period
            }
        }
        return Art(width: width, height: height, rabbitGlow: rabbitGlow, captionGlow: captionGlow,
                   rabbitMask: rabbit, litMask: lit, scanlines: scanlines)
    }

    /// `lines` of the splash drawn as the terminal shows them: half blocks as rectangles, other
    /// characters in the terminal's font.
    private static func sharp(plan: Splash.Plan, lines: Range<Int>, font: NSFont, cell: CGSize, scale: CGFloat,
                              pad: CGFloat, size: (Int, Int)) -> CGImage? {
        guard !lines.isEmpty else { return nil }
        return bitmap(size.0, size.1) { context in
            // Points, y down from the top.
            context.translateBy(x: 0, y: CGFloat(size.1))
            context.scaleBy(x: scale, y: -scale)
            context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            func color(_ c: Splash.RGB) -> CGColor {
                CGColor(srgbRed: CGFloat(c.red) / 255, green: CGFloat(c.green) / 255, blue: CGFloat(c.blue) / 255, alpha: 1)
            }
            let baseline = (cell.height + font.ascender + font.descender) / 2
            for row in lines {
                for (column, item) in plan.canvas.lines[row].enumerated() where item.character != " " {
                    let x = pad + CGFloat(column) * cell.width, y = pad + CGFloat(row) * cell.height
                    let half = cell.height / 2
                    switch item.character {
                    case "▀":
                        if let c = item.color { context.setFillColor(color(c)); context.fill(CGRect(x: x, y: y, width: cell.width, height: half)) }
                        if let c = item.background { context.setFillColor(color(c)); context.fill(CGRect(x: x, y: y + half, width: cell.width, height: half)) }
                    case "▄":
                        if let c = item.color { context.setFillColor(color(c)); context.fill(CGRect(x: x, y: y + half, width: cell.width, height: half)) }
                    default:
                        guard let c = item.color else { continue }
                        let text = NSAttributedString(string: String(item.character), attributes: [
                            .font: font, .foregroundColor: NSColor(cgColor: color(c)) ?? .green,
                        ])
                        context.textPosition = CGPoint(x: x, y: y + baseline)
                        CTLineDraw(CTLineCreateWithAttributedString(text), context)
                    }
                }
            }
        }
    }

    private static func blur(_ image: CGImage, sigma: CGFloat) -> CGImage? {
        let input = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        filter.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(sigma, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: input.extent) else { return nil }
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(output, from: input.extent)
    }

    private static func bitmap(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> CGImage? {
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        draw(context)
        return context.makeImage()
    }
}
