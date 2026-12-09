import AppKit

/// The splash shown once per launch, only in the very first terminal (never in tabs, windows or
/// other displays' drop-downs opened after it), before its shell starts: the leaping rabbit from
/// the logo in plain ASCII (" .:-=+*#%@", lit from above), "R   A   B   B   I   T" under it with
/// a thin rule, then a short caption. All of it is ordinary terminal text, sized to the
/// drop-down's height at launch, so it scrolls and clears (⌘E, `clear`) like any other output.
/// The splash is always Phosphor Green, Rabbit's own color, whatever text color is chosen in
/// Preferences. The text is fixed and written into the terminal by Rabbit itself (only 24-bit
/// color codes and a reset), so it adds nothing a program could reach or change.
enum Splash {
    private static var shown = false

    /// The text the first terminal shows before its shell starts, the first time this is asked
    /// during a launch; nil every time after that. `cellAspect` is a cell's height over its width.
    @MainActor static func take(columns: Int, rows: Int, cellAspect: Double) -> String? {
        guard !shown else { return nil }
        shown = true
        return text(columns: columns, rows: rows, cellAspect: cellAspect,
                    theme: ColorTheme(.phosphorGreen, inactiveStrength: 68), hotKey: Settings.hotKey.display)
    }

    /// The most rows the rabbit takes, however tall the drop-down.
    static let maxArtRows = 14
    /// Fewer rows than this and the rabbit is left out.
    static let minArtRows = 4

    /// Rows: a blank line, the rabbit, a blank line, the wordmark and its rule (2), the caption (4),
    /// a blank line and the shell's prompt, so nothing scrolls off the top. Too small for the
    /// rabbit: the caption alone (named); too narrow for the caption: one line.
    static func text(columns: Int, rows: Int, cellAspect: Double, theme: ColorTheme, hotKey: String) -> String {
        let palette = Palette(theme)
        let caption = captionCanvas(palette, hotKey: hotKey)
        guard columns >= caption.width + 2 else {
            return "\r\n" + Canvas(lines: [Array("Rabbit").map { Cell($0, palette.text) }]).padded(left: 1).render()
        }
        // As many rows as fit, then fewer if the rabbit would be wider than the pane.
        var artRows = min(maxArtRows, rows - 10)
        let aspect = rabbitAspect * max(1, cellAspect)
        while artRows >= minArtRows, Int((Double(artRows) * aspect).rounded()) > columns - 2 { artRows -= 1 }
        guard artRows >= minArtRows else {
            return "\r\n" + captionCanvas(palette, hotKey: hotKey, named: true).padded(left: 1).render()
        }
        let art = rabbitCanvas(palette, columns: Int((Double(artRows) * aspect).rounded()), rows: artRows)
        let drawing = art.centered(with: wordmarkCanvas(palette), gap: 1).centered(with: caption, gap: 0)
        return "\r\n" + drawing.padded(left: 1).render()
    }

    // MARK: Rabbit

    static let ramp = Array(" .:-=+*#%@")

    /// The rabbit in ramp characters picked by how much of each cell it covers, dimmer and
    /// sparser toward its feet.
    static func rabbitCanvas(_ palette: Palette, columns: Int, rows: Int) -> Canvas {
        let coverage = rabbitCoverage(columns: columns, rows: rows)
        let last = Double(max(1, rows - 1))
        return Canvas(lines: (0..<rows).map { y in
            let down = Double(y) / last
            let color = palette.text.scaled(0.4 + 0.6 * (1 - down))
            return (0..<columns).map { x in
                let c = coverage[y * columns + x]
                guard c >= 0.04 else { return .blank }
                let level = max(1, min(ramp.count - 1, Int((c * (1 - 0.4 * down) * Double(ramp.count - 1)).rounded())))
                return Cell(ramp[level], color)
            }
        })
    }

    // MARK: Wordmark

    /// "R   A   B   B   I   T" over a thin rule.
    static func wordmarkCanvas(_ palette: Palette) -> Canvas {
        let word = "RABBIT".map(String.init).joined(separator: "   ")
        let rule = String(repeating: "─", count: word.count + 4)
        return Canvas(lines: [word.map { Cell($0, palette.bright) }]).centered(
            with: Canvas(lines: [rule.map { Cell($0, palette.dim) }]), gap: 0)
    }

    // MARK: Caption

    /// The title, the version, a blank line and the main shortcuts; `named` starts the title with
    /// "Rabbit ·" (when the wordmark is left out).
    static func captionCanvas(_ palette: Palette, hotKey: String, named: Bool = false) -> Canvas {
        let version = AppVersion.version.map { "v\($0)" } ?? "development build"
        // The shortcuts themselves bright, their descriptions dim.
        let hints: [(String, RGB)] = [
            (hotKey, palette.text), (" show/hide  ", palette.dim),
            ("⌘`", palette.text), (" tabs  ", palette.dim),
            ("⌘W", palette.text), (" window  ", palette.dim),
            ("⌘S", palette.text), (" switch", palette.dim),
        ]
        let shortcuts = hints.flatMap { text, color in text.map { Cell($0, color) } }
        // The title, with the version on the line under it, both centered over the shortcuts.
        let titles = [("\(named ? "Rabbit · " : "")a drop-down terminal for macOS", palette.dim), (version, palette.dimmer)]
            .map { text, color in text.map { Cell($0, color) } }
        let width = max(shortcuts.count, titles.map(\.count).max() ?? 0)
        let centered = titles.map { Array(repeating: Cell.blank, count: (width - $0.count) / 2) + $0 }
        return Canvas(lines: centered + [[], shortcuts])
    }

    // MARK: Colors

    struct RGB: Equatable {
        var red, green, blue: Int

        init(_ color: NSColor) {
            let srgb = color.usingColorSpace(.sRGB) ?? color
            red = Int((srgb.redComponent * 255).rounded())
            green = Int((srgb.greenComponent * 255).rounded())
            blue = Int((srgb.blueComponent * 255).rounded())
        }

        /// Moves `amount` (0…1) of the way toward `other`.
        func mixed(with other: RGB, _ amount: Double) -> RGB {
            func mix(_ a: Int, _ b: Int) -> Int { Int((Double(a) + Double(b - a) * amount).rounded()) }
            var result = self
            result.red = mix(red, other.red)
            result.green = mix(green, other.green)
            result.blue = mix(blue, other.blue)
            return result
        }

        func scaled(_ factor: Double) -> RGB { mixed(with: RGB(.black), 1 - factor) }
    }

    struct Palette {
        let text: RGB     // the rabbit's top and the shortcut keys
        let bright: RGB   // the wordmark
        let dim: RGB      // the rule, title and shortcut descriptions
        let dimmer: RGB   // the version

        init(_ theme: ColorTheme) {
            text = RGB(theme.text)
            bright = text.mixed(with: RGB(.white), 0.6)
            dim = text.scaled(0.5)
            dimmer = text.scaled(0.3)
        }
    }

    // MARK: Canvas

    struct Cell {
        let character: Character
        let color: RGB?
        let background: RGB?

        init(_ character: Character, _ color: RGB?, background: RGB? = nil) {
            self.character = character
            self.color = color
            self.background = background
        }

        static let blank = Cell(" ", nil)
    }

    struct Canvas {
        var lines: [[Cell]]

        var width: Int { lines.map(\.count).max() ?? 0 }

        func padded(left: Int) -> Canvas {
            Canvas(lines: lines.map { Array(repeating: .blank, count: left) + $0 })
        }

        /// This one above `other`, `gap` blank lines apart, the narrower of the two centered.
        func centered(with other: Canvas, gap: Int) -> Canvas {
            let top = padded(left: max(0, (other.width - width) / 2))
            let bottom = other.padded(left: max(0, (width - other.width) / 2))
            return Canvas(lines: top.lines + Array(repeating: [], count: gap) + bottom.lines)
        }

        /// The text with 24-bit color codes, trailing blanks dropped, lines ending in CR LF.
        func render() -> String {
            var output = ""
            for line in lines {
                var current: (RGB?, RGB?) = (nil, nil)
                let lastVisible = line.lastIndex { $0.character != " " } ?? -1
                for cell in line.prefix(lastVisible + 1) {
                    let wanted = cell.character == " " ? (current.0, nil) : (cell.color, cell.background)
                    if wanted.0 != current.0 || wanted.1 != current.1 {
                        output += "\u{1B}[0"
                        if let color = wanted.0 { output += ";38;2;\(color.red);\(color.green);\(color.blue)" }
                        if let color = wanted.1 { output += ";48;2;\(color.red);\(color.green);\(color.blue)" }
                        output += "m"
                        current = wanted
                    }
                    output.append(cell.character)
                }
                output += "\u{1B}[0m\r\n"
            }
            return output
        }
    }
}
