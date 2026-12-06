import AppKit

/// Everything the drop-down window shows, back to front:
///  - Apple's blur of whatever is behind the window (NSVisualEffectView, a public API),
///  - the terminal (tabs and panes),
///  - below the terminal, a short band where the background and the blur fade away to nothing,
///    so the drop-down has a soft bottom edge instead of a hard line.
/// The terminal and its fade band slide together like a window shade; the blur stays put.
@MainActor
final class DropDownBackdrop: NSView {
    /// How tall the soft bottom edge is. It sits entirely below the terminal, so it never
    /// touches the text.
    static let softEdgeHeight: CGFloat = 56

    /// The fade below the terminal.
    static var fadeHeight: CGFloat { softEdgeHeight }

    /// How much of the background (and blur) is left at `t`, from 1 at the terminal's bottom
    /// edge (t = 0) to 0 at the bottom of the window (t = 1). An eased curve (smoothstep), not a
    /// straight line: a straight fade shows a faint line where it starts and where it ends;
    /// this one leaves and arrives gently, so neither end shows.
    nonisolated static func fadeAlpha(_ t: CGFloat) -> CGFloat {
        let t = min(max(t, 0), 1)
        return 1 - t * t * (3 - 2 * t)
    }

    /// Points along the curve used to draw the gradients (more than enough for a smooth ramp).
    nonisolated static let fadeStops: [CGFloat] = (0...24).map { CGFloat($0) / 24 }

    /// The part that slides when the drop-down shows and hides: the terminal and its fade.
    let shade = NSView()
    private let blur = NSVisualEffectView()
    private let fade = FadeBand()
    private let terminal: NSView
    /// Called when the pointer moves onto the soft fade.
    var onPointerEnteredFade: (() -> Void)? {
        get { fade.onPointerEntered }
        set { fade.onPointerEntered = newValue }
    }

    /// The soft fade's frame in this view (nil when it's off).
    var fadeFrame: NSRect? {
        fade.isHidden || fade.frame.height <= 0 ? nil : fade.frame
    }

    private var maskSize = NSSize.zero
    private var maskBand: CGFloat = -1

    init(terminal: NSView) {
        self.terminal = terminal
        super.init(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        blur.blendingMode = .behindWindow
        blur.material = .hudWindow
        blur.state = .active                       // stays blurred when another app is in front
        blur.appearance = NSAppearance(named: .darkAqua)
        blur.autoresizingMask = []
        addSubview(blur)

        shade.wantsLayer = true
        shade.autoresizingMask = []
        addSubview(shade)
        terminal.autoresizingMask = []
        shade.addSubview(terminal)
        fade.autoresizingMask = []
        shade.addSubview(fade)

        applySettings()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// The background the band fades from (it follows the opacity setting).
    func applySettings() {
        fade.color = Theme.background.withAlphaComponent(Settings.opacity)
        layoutLayers()
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        layoutLayers()
    }

    override func layout() {
        super.layout()
        layoutLayers()
    }

    private func layoutLayers() {
        let band = min(Self.fadeHeight, bounds.height)
        blur.frame = bounds
        shade.frame = bounds
        terminal.frame = NSRect(x: 0, y: band, width: bounds.width, height: bounds.height - band)
        fade.frame = NSRect(x: 0, y: 0, width: bounds.width, height: band)
        fade.isHidden = band <= 0
        if bounds.size != maskSize || band != maskBand {
            maskSize = bounds.size
            maskBand = band
            blur.maskImage = band > 0 ? Self.mask(size: bounds.size, fade: band) : nil   // off: the blur ends with the window
        }
    }

    /// Opaque over the terminal, fading to clear over the bottom band (on the same eased curve
    /// as the background), so the blur fades out with it.
    private static func mask(size: NSSize, fade band: CGFloat) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSRect(x: 0, y: band, width: rect.width, height: max(0, rect.height - band)).fill()
            // Drawn from the bottom (location 0) up to the terminal's edge (location 1).
            let colors = fadeStops.map { NSColor.black.withAlphaComponent(fadeAlpha(1 - $0)) }
            var locations = fadeStops
            NSGradient(colors: colors, atLocations: &locations, colorSpace: .sRGB)?
                .draw(in: NSRect(x: 0, y: 0, width: rect.width, height: band), angle: 90)
            return true
        }
    }
}

/// The soft bottom edge: the drop-down's background color, fading to clear downwards on the
/// eased curve.
private final class FadeBand: NSView {
    private let gradient = CAGradientLayer()
    var onPointerEntered: (() -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        onPointerEntered?()
    }

    var color: NSColor = .black {
        didSet { updateColors() }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        gradient.startPoint = CGPoint(x: 0.5, y: 1)   // top: the background color
        gradient.endPoint = CGPoint(x: 0.5, y: 0)     // bottom: clear
        layer?.addSublayer(gradient)
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        CATransaction.commit()
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsLayout = true
    }

    private func updateColors() {
        let alpha = color.alphaComponent
        gradient.colors = DropDownBackdrop.fadeStops.map {
            color.withAlphaComponent(alpha * DropDownBackdrop.fadeAlpha($0)).cgColor
        }
        gradient.locations = DropDownBackdrop.fadeStops.map { NSNumber(value: Double($0)) }
    }
}
