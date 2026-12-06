import AppKit

/// The splash shown once per launch, only in the very first terminal (never in tabs, windows or
/// other displays' drop-downs opened after it), before its shell starts: the leaping rabbit from
/// the logo in half-block pixels (▀ ▄, two pixels per cell), phosphor green fading toward its
/// feet, then a short caption. All of it is ordinary terminal text, sized to the drop-down's
/// height at launch, so it scrolls and clears (⌘E, `clear`) like any other output. SplashGlow
/// adds #14's CRT look on top: phosphor bloom, scanlines and a faint flicker.
/// The splash is always Phosphor Green, Rabbit's own color, whatever text color is chosen in
/// Preferences. The text is fixed and written into the terminal by Rabbit itself (only 24-bit
/// color codes and a reset), so it adds nothing a program could reach or change.
enum Splash {
    private static var shown = false

    /// What the first terminal shows before its shell starts, the first time this is asked
    /// during a launch; nil every time after that. `cellAspect` is a cell's height over its width.
    @MainActor static func take(columns: Int, rows: Int, cellAspect: Double) -> Plan? {
        guard !shown else { return nil }
        shown = true
        return plan(columns: columns, rows: rows, cellAspect: cellAspect,
                    theme: ColorTheme(.phosphorGreen, inactiveStrength: 68), hotKey: Settings.hotKey.display)
    }

    /// The splash: its text, the lines it draws (after the blank line it starts with), and how
    /// many of them are the rabbit (0 when it's left out). SplashGlow lays #14's phosphor bloom,
    /// scanlines and flicker over those lines.
    struct Plan {
        let canvas: Canvas
        let artRows: Int
        var text: String { "\r\n" + canvas.render() }
    }

    /// The most rows the rabbit takes, however tall the drop-down.
    static let maxArtRows = 15
    /// Fewer rows than this and the rabbit is left out.
    static let minArtRows = 4

    /// Rows: a blank line, the rabbit, two blank lines, the caption (3), a blank line and the
    /// shell's prompt, so nothing scrolls off the top. Too small for the rabbit: the caption
    /// alone (named); too narrow for the caption: one line.
    static func plan(columns: Int, rows: Int, cellAspect: Double, theme: ColorTheme, hotKey: String) -> Plan {
        let palette = Palette(theme)
        let caption = captionCanvas(palette, hotKey: hotKey)
        guard columns >= caption.width + 2 else {
            return Plan(canvas: Canvas(lines: [Array("Rabbit").map { Cell($0, palette.text) }]).padded(left: 1), artRows: 0)
        }
        // As many rows as fit, then fewer if the rabbit would be wider than the pane. Each cell
        // holds two pixels stacked, each half a cell tall.
        var artRows = min(maxArtRows, rows - 8)
        let aspect = rabbitAspect * max(1, cellAspect)
        while artRows >= minArtRows, Int((Double(artRows) * aspect).rounded()) > columns - 2 { artRows -= 1 }
        guard artRows >= minArtRows else {
            return Plan(canvas: captionCanvas(palette, hotKey: hotKey, named: true).padded(left: 1), artRows: 0)
        }
        let art = rabbitCanvas(palette, columns: Int((Double(artRows) * aspect).rounded()), rows: artRows)
        return Plan(canvas: art.centered(with: caption, gap: 2).padded(left: 1), artRows: artRows)
    }

    static func text(columns: Int, rows: Int, cellAspect: Double, theme: ColorTheme, hotKey: String) -> String {
        plan(columns: columns, rows: rows, cellAspect: cellAspect, theme: theme, hotKey: hotKey).text
    }

    // MARK: Rabbit

    /// The rabbit in half blocks: a pixel is lit where the rabbit covers at least half of it,
    /// bright at the ears and dimmer toward the feet.
    static func rabbitCanvas(_ palette: Palette, columns: Int, rows: Int) -> Canvas {
        let pixelRows = rows * 2
        let coverage = rabbitCoverage(columns: columns, rows: pixelRows)
        let dark = palette.text.scaled(0.15)
        func lit(_ x: Int, _ y: Int) -> Bool { coverage[y * columns + x] >= 0.5 }
        func color(_ y: Int) -> RGB { dark.mixed(with: palette.text, 0.92 * (1 - 0.35 * Double(y) / Double(pixelRows))) }
        return Canvas(lines: (0..<rows).map { row in
            let top = row * 2, bottom = top + 1
            return (0..<columns).map { x in
                switch (lit(x, top), lit(x, bottom)) {
                case (true, true): return Cell("▀", color(top), background: color(bottom))
                case (true, false): return Cell("▀", color(top))
                case (false, true): return Cell("▄", color(bottom))
                case (false, false): return .blank
                }
            }
        })
    }

    // MARK: Caption

    /// The title, the version and the main shortcuts; `named` starts the title with "Rabbit ·"
    /// (when the rabbit is left out).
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
        let titles = [("\(named ? "Rabbit · " : "")a drop-down terminal for macOS", palette.title), (version, palette.dim)]
            .map { text, color in text.map { Cell($0, color) } }
        let width = max(shortcuts.count, titles.map(\.count).max() ?? 0)
        let centered = titles.map { Array(repeating: Cell.blank, count: (width - $0.count) / 2) + $0 }
        return Canvas(lines: centered + [shortcuts])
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
        let text: RGB     // the rabbit's ears and the shortcut keys
        let title: RGB    // the title
        let dim: RGB      // the version and shortcut descriptions

        init(_ theme: ColorTheme) {
            text = RGB(theme.text)
            title = text.scaled(0.78)
            dim = text.scaled(0.48)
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

        /// Each line's characters with trailing blanks dropped (what the terminal reads back).
        var plainLines: [String] {
            lines.map { String(String($0.map(\.character)).reversed().drop { $0 == " " }.reversed()) }
        }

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
