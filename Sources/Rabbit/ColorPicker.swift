import AppKit

/// Rabbit's own text color picker, shown as a sheet on Preferences: a hue / saturation wheel
/// with a brightness slider, red, green and blue (0–255) as sliders and numbers, and a hex
/// field. Changes show in the terminal as you make them; Cancel puts the old color back.
///
/// It's Rabbit's own rather than macOS's color panel (NSColorPanel) on purpose: that panel looks
/// for third-party color picker plug-ins to load into the app, keeps color lists in
/// ~/Library/Colors, and has an eyedropper that reads the screen. None of that is needed to
/// pick one color.
@MainActor
final class ColorPickerSheet: NSWindowController, NSTextFieldDelegate {
    private let original: TextColor
    private let onChange: (TextColor) -> Void
    private var completion: ((TextColor?) -> Void)?
    /// Set once Done or Cancel is pressed: nothing after that (a field ending its editing as
    /// the sheet closes) may change the color again.
    private var finished = false

    /// What you've picked (may be too dark; what's applied is `chosen.readable`).
    private var chosen: TextColor
    /// Kept separately from `chosen` so the wheel doesn't lose its place at gray or black.
    private var hue: Double = 0
    private var saturation: Double = 0
    private var brightness: Double = 1

    private let wheel = ColorWheelView()
    private let brightnessSlider = NSSlider()
    private let hexField = NSTextField()
    private let channelSliders = [NSSlider(), NSSlider(), NSSlider()]
    private let channelFields = [NSTextField(), NSTextField(), NSTextField()]
    private let preview = ColorPreviewView()
    private let darkNote = NSTextField(labelWithString: "Lightened so the text stays readable on black.")

    /// `onChange` gets every color as you pick it, already made readable.
    init(color: TextColor, onChange: @escaping (TextColor) -> Void) {
        original = color
        chosen = color
        self.onChange = onChange
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isRestorable = false
        super.init(window: window)
        (hue, saturation, brightness) = Self.hsb(of: color)
        buildUI()
        refresh(except: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Shows the picker as a sheet on `parent`. `completion` gets the new color after Done, or
    /// nil after Cancel (the old color is already back by then).
    func begin(on parent: NSWindow, completion: @escaping (TextColor?) -> Void) {
        guard let window else { return }
        self.completion = completion
        parent.beginSheet(window)
        window.makeFirstResponder(nil)
    }

    // MARK: Layout

    private func buildUI() {
        wheel.onPick = { [weak self] hue, saturation in
            guard let self else { return }
            self.hue = hue
            self.saturation = saturation
            self.chosen = Self.color(hue: hue, saturation: saturation, brightness: self.brightness)
            self.refresh(except: self.wheel)
        }
        wheel.translatesAutoresizingMaskIntoConstraints = false
        wheel.widthAnchor.constraint(equalToConstant: 200).isActive = true
        wheel.heightAnchor.constraint(equalToConstant: 200).isActive = true
        wheel.setAccessibilityLabel("Hue and saturation")

        brightnessSlider.isVertical = true
        brightnessSlider.minValue = 0
        brightnessSlider.maxValue = 100
        brightnessSlider.isContinuous = true
        brightnessSlider.target = self
        brightnessSlider.action = #selector(brightnessChanged)
        brightnessSlider.toolTip = "Brightness"
        brightnessSlider.heightAnchor.constraint(equalToConstant: 200).isActive = true

        let wheelRow = NSStackView(views: [wheel, brightnessSlider])
        wheelRow.orientation = .horizontal
        wheelRow.alignment = .centerY
        wheelRow.spacing = 12

        preview.translatesAutoresizingMaskIntoConstraints = false
        preview.widthAnchor.constraint(equalToConstant: 250).isActive = true
        preview.heightAnchor.constraint(equalToConstant: 64).isActive = true

        hexField.placeholderString = "3DFF6B"
        hexField.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        hexField.delegate = self
        hexField.target = self
        hexField.action = #selector(hexEntered)
        hexField.widthAnchor.constraint(equalToConstant: 90).isActive = true
        hexField.toolTip = "Six hex digits (or three), with or without #"
        let hexRow = labeledRow("Hex #", [hexField])

        var rows: [NSView] = [preview, hexRow]
        for (index, name) in ["Red", "Green", "Blue"].enumerated() {
            let slider = channelSliders[index]
            slider.minValue = 0
            slider.maxValue = 255
            slider.isContinuous = true
            slider.tag = index
            slider.target = self
            slider.action = #selector(channelSliderChanged(_:))
            slider.widthAnchor.constraint(equalToConstant: 150).isActive = true
            let field = channelFields[index]
            field.tag = index
            field.alignment = .right
            field.delegate = self
            field.target = self
            field.action = #selector(channelFieldEntered(_:))
            field.widthAnchor.constraint(equalToConstant: 44).isActive = true
            field.toolTip = "\(name), 0 to 255"
            rows.append(labeledRow(name, [slider, field]))
        }
        darkNote.textColor = .secondaryLabelColor
        darkNote.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        rows.append(darkNote)

        let controls = NSStackView(views: rows)
        controls.orientation = .vertical
        controls.alignment = .leading
        controls.spacing = 8
        controls.setCustomSpacing(14, after: preview)

        let top = NSStackView(views: [wheelRow, controls])
        top.orientation = .horizontal
        top.alignment = .top
        top.spacing = 22

        let resetButton = NSButton(title: "Phosphor Green", target: self, action: #selector(resetToDefault))
        resetButton.toolTip = "Rabbit's default text color, #\(TextColor.phosphorGreen.hex)"
        let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancelButton.keyEquivalent = "\u{1b}"
        let doneButton = NSButton(title: "Done", target: self, action: #selector(done))
        doneButton.keyEquivalent = "\r"
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let buttons = NSStackView(views: [resetButton, spacer, cancelButton, doneButton])
        buttons.orientation = .horizontal
        buttons.spacing = 10

        let stack = NSStackView(views: [top, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 20
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        buttons.widthAnchor.constraint(equalTo: top.widthAnchor).isActive = true

        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        window?.contentView = content
        window?.setContentSize(content.fittingSize)
    }

    private func labeledRow(_ title: String, _ controls: [NSView]) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.widthAnchor.constraint(equalToConstant: 46).isActive = true
        let row = NSStackView(views: [label] + controls)
        row.orientation = .horizontal
        row.spacing = 8
        return row
    }

    // MARK: Changes

    /// Shows `chosen` in every control except `source` (the one you're using), and applies it.
    private func refresh(except source: AnyObject?) {
        guard !finished else { return }
        let applied = chosen.readable
        if source !== wheel {
            wheel.brightness = brightness
            wheel.hue = hue
            wheel.saturation = saturation
        }
        if source !== brightnessSlider { brightnessSlider.doubleValue = brightness * 100 }
        wheel.brightness = brightness
        let channels = [chosen.red, chosen.green, chosen.blue]
        for index in 0..<3 {
            if source !== channelSliders[index] { channelSliders[index].integerValue = channels[index] }
            if source !== channelFields[index] { channelFields[index].stringValue = String(channels[index]) }
        }
        if source !== hexField { hexField.stringValue = chosen.hex }
        darkNote.alphaValue = chosen.isReadable ? 0 : 1   // keeps its space, so the sheet never changes size
        preview.color = applied
        onChange(applied)
    }

    /// After a change to red, green, blue or hex: works out hue / saturation / brightness, but
    /// keeps the hue at gray and both hue and saturation at black, so the wheel doesn't jump.
    private func colorChangedByChannels(source: AnyObject) {
        let (h, s, b) = Self.hsb(of: chosen)
        if b > 0 {
            if s > 0 { hue = h }
            saturation = s
        }
        brightness = b
        refresh(except: source)
    }

    @objc private func brightnessChanged() {
        brightness = brightnessSlider.doubleValue / 100
        chosen = Self.color(hue: hue, saturation: saturation, brightness: brightness)
        refresh(except: brightnessSlider)
    }

    @objc private func channelSliderChanged(_ sender: NSSlider) {
        setChannel(sender.tag, to: sender.integerValue)
        colorChangedByChannels(source: sender)
    }

    @objc private func channelFieldEntered(_ sender: NSTextField) {
        commitChannelField(sender)
    }

    @objc private func hexEntered() {
        commitHexField()
    }

    /// Typing in a field shows the color as soon as what's typed is a whole valid value.
    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        if field === hexField {
            let text = field.stringValue.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
            if text.count == 6, let color = TextColor(hex: text) {
                chosen = color
                colorChangedByChannels(source: hexField)
            }
        } else if let value = Self.channelValue(field.stringValue) {
            setChannel(field.tag, to: value)
            colorChangedByChannels(source: field)
        }
    }

    /// Leaving a field: anything that isn't a valid value goes back to the current one.
    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        if field === hexField { commitHexField() } else { commitChannelField(field) }
    }

    private func commitHexField() {
        if let color = TextColor(hex: hexField.stringValue) {
            chosen = color
            colorChangedByChannels(source: self)   // also rewrites the field in full, e.g. #3F6 → 33FF66
        } else {
            NSSound.beep()
            hexField.stringValue = chosen.hex
        }
    }

    private func commitChannelField(_ field: NSTextField) {
        if let value = Self.channelValue(field.stringValue) {
            setChannel(field.tag, to: value)
            colorChangedByChannels(source: self)
        } else {
            NSSound.beep()
            refresh(except: nil)
        }
    }

    private static func channelValue(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard (1...3).contains(trimmed.count), trimmed.allSatisfy(\.isASCII),
              let value = Int(trimmed), (0...255).contains(value) else { return nil }
        return value
    }

    private func setChannel(_ index: Int, to value: Int) {
        chosen = TextColor(red: index == 0 ? value : chosen.red,
                           green: index == 1 ? value : chosen.green,
                           blue: index == 2 ? value : chosen.blue)
    }

    @objc private func resetToDefault() {
        window?.makeFirstResponder(nil)
        chosen = .phosphorGreen
        (hue, saturation, brightness) = Self.hsb(of: chosen)
        refresh(except: nil)
    }

    @objc private func cancel() {
        finished = true
        onChange(original)
        finish(with: nil)
    }

    @objc private func done() {
        window?.makeFirstResponder(nil)   // takes in a value still being typed
        finish(with: chosen.readable)
    }

    private func finish(with result: TextColor?) {
        finished = true
        guard let window else { return }
        window.sheetParent?.endSheet(window)
        window.orderOut(nil)
        completion?(result)
        completion = nil
    }

    // MARK: HSB in sRGB

    nonisolated static func hsb(of color: TextColor) -> (Double, Double, Double) {
        let r = Double(color.red) / 255, g = Double(color.green) / 255, b = Double(color.blue) / 255
        let maxC = max(r, g, b), minC = min(r, g, b), delta = maxC - minC
        var hue = 0.0
        if delta > 0 {
            if maxC == r { hue = (g - b) / delta }
            else if maxC == g { hue = (b - r) / delta + 2 }
            else { hue = (r - g) / delta + 4 }
            hue /= 6
            if hue < 0 { hue += 1 }
        }
        return (hue, maxC > 0 ? delta / maxC : 0, maxC)
    }

    nonisolated static func rgb(hue: Double, saturation: Double, brightness: Double) -> (Double, Double, Double) {
        let h = (hue - hue.rounded(.down)) * 6
        let sector = Int(h) % 6
        let f = h - Double(Int(h))
        let v = brightness, p = v * (1 - saturation), q = v * (1 - saturation * f), t = v * (1 - saturation * (1 - f))
        switch sector {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }

    nonisolated static func color(hue: Double, saturation: Double, brightness: Double) -> TextColor {
        let (r, g, b) = rgb(hue: hue, saturation: saturation, brightness: brightness)
        return TextColor(red: Int((r * 255).rounded()), green: Int((g * 255).rounded()), blue: Int((b * 255).rounded()))
    }
}

/// A hue / saturation disc at the current brightness: hue around the circle (red to the
/// right), saturation from the center out. Click or drag to pick.
final class ColorWheelView: NSView {
    var onPick: ((Double, Double) -> Void)?
    var hue: Double = 0 { didSet { needsDisplay = true } }
    var saturation: Double = 0 { didSet { needsDisplay = true } }
    var brightness: Double = 1 {
        didSet { if brightness != oldValue { cachedImage = nil; needsDisplay = true } }
    }
    private var cachedImage: CGImage?
    private var cachedScale: CGFloat = 0

    override var isFlipped: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var radius: CGFloat { min(bounds.width, bounds.height) / 2 - 1 }
    private var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let scale = window?.backingScaleFactor ?? 2
        if cachedImage == nil || cachedScale != scale {
            cachedImage = makeImage(scale: scale)
            cachedScale = scale
        }
        if let image = cachedImage {
            context.draw(image, in: bounds)
        }
        // The marker: a ring at the picked hue and saturation, white inside black so it shows on any color.
        let angle = hue * 2 * .pi
        let point = CGPoint(x: center.x + cos(angle) * saturation * radius,
                            y: center.y + sin(angle) * saturation * radius)
        let ring = NSRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12)
        NSColor.black.withAlphaComponent(0.6).setStroke()
        let outer = NSBezierPath(ovalIn: ring.insetBy(dx: -1, dy: -1))
        outer.lineWidth = 1
        outer.stroke()
        NSColor.white.setStroke()
        let inner = NSBezierPath(ovalIn: ring)
        inner.lineWidth = 2
        inner.stroke()
    }

    private func makeImage(scale: CGFloat) -> CGImage? {
        let width = Int(bounds.width * scale), height = Int(bounds.height * scale)
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let r = Double(radius * scale)
        let cx = Double(center.x * scale), cy = Double(center.y * scale)
        for y in 0..<height {
            // Bitmap rows run top to bottom; the view's y runs bottom to top.
            let dy = Double(height - 1 - y) + 0.5 - cy
            for x in 0..<width {
                let dx = Double(x) + 0.5 - cx
                let distance = (dx * dx + dy * dy).squareRoot()
                let alpha = min(max(r - distance + 0.5, 0), 1)   // smooth edge
                guard alpha > 0 else { continue }
                var hue = atan2(dy, dx) / (2 * .pi)
                if hue < 0 { hue += 1 }
                let (red, green, blue) = ColorPickerSheet.rgb(hue: hue, saturation: min(distance / r, 1), brightness: brightness)
                let i = (y * width + x) * 4
                pixels[i] = UInt8((red * alpha * 255).rounded())     // premultiplied
                pixels[i + 1] = UInt8((green * alpha * 255).rounded())
                pixels[i + 2] = UInt8((blue * alpha * 255).rounded())
                pixels[i + 3] = UInt8((alpha * 255).rounded())
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    override func mouseDown(with event: NSEvent) { pick(event) }
    override func mouseDragged(with event: NSEvent) { pick(event) }

    private func pick(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let dx = Double(point.x - center.x), dy = Double(point.y - center.y)
        var hue = atan2(dy, dx) / (2 * .pi)
        if hue < 0 { hue += 1 }
        let saturation = min((dx * dx + dy * dy).squareRoot() / Double(radius), 1)
        self.hue = hue
        self.saturation = saturation
        onPick?(hue, saturation)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        cachedImage = nil
        needsDisplay = true
    }
}

/// A bit of terminal on black: a line in the selected pane's color, and one faded the way
/// other panes show it.
final class ColorPreviewView: NSView {
    var color: TextColor = .phosphorGreen { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5)
        NSColor.black.setFill()
        box.fill()
        NSColor.separatorColor.setStroke()
        box.stroke()
        let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let lines: [(String, NSColor)] = [("~ % echo selected pane", color.nsColor),
                                          ("~ % other panes", color.faded(strength: Settings.inactivePaneText))]
        for (index, line) in lines.enumerated() {
            let text = NSAttributedString(string: line.0, attributes: [.font: font, .foregroundColor: line.1])
            text.draw(at: NSPoint(x: 12, y: bounds.height - 26 - CGFloat(index) * 22))
        }
    }
}
