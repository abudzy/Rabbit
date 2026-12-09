import AppKit

/// The terminal's text color: one sRGB color, 0–255 per channel, stored as six hex digits
/// ("3DFF6B"). Rabbit is one color on black, like a monochrome CRT; the color is the only
/// thing about it you choose. Programs can't change it (color-change escape sequences are
/// removed from SwiftTerm).
struct TextColor: Equatable {
    let red: Int
    let green: Int
    let blue: Int

    /// Phosphor Green, the default.
    static let phosphorGreen = TextColor(red: 0x3D, green: 0xFF, blue: 0x6B)

    /// The darkest text allowed (relative luminance, WCAG): pure blue (0, 0, 255) is just above
    /// it. Anything darker is lightened to it, so the text can never vanish into the black.
    static let minimumLuminance = 0.07

    init(red: Int, green: Int, blue: Int) {
        self.red = min(max(red, 0), 255)
        self.green = min(max(green, 0), 255)
        self.blue = min(max(blue, 0), 255)
    }

    /// "3DFF6B", "#3dff6b", "#3F6" or "3f6"; nil for anything else.
    init?(hex: String) {
        var digits = hex.trimmingCharacters(in: .whitespaces)
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.count == 3 || digits.count == 6,
              digits.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "0123456789abcdefABCDEF").contains($0) }),
              var value = Int(digits, radix: 16) else { return nil }
        if digits.count == 3 {   // #3F6 = #33FF66
            let r = (value >> 8) & 0xF, g = (value >> 4) & 0xF, b = value & 0xF
            value = (r * 17) << 16 | (g * 17) << 8 | (b * 17)
        }
        self.init(red: (value >> 16) & 0xFF, green: (value >> 8) & 0xFF, blue: value & 0xFF)
    }

    /// Any color, converted to sRGB and rounded to whole 0–255 steps.
    init(_ color: NSColor) {
        let srgb = color.usingColorSpace(.sRGB) ?? .white
        self.init(red: Int((srgb.redComponent * 255).rounded()),
                  green: Int((srgb.greenComponent * 255).rounded()),
                  blue: Int((srgb.blueComponent * 255).rounded()))
    }

    /// Six uppercase hex digits, no "#".
    var hex: String { String(format: "%02X%02X%02X", red, green, blue) }

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }

    /// Relative luminance (WCAG 2): 0 for black, 1 for white.
    var luminance: Double {
        func linear(_ channel: Int) -> Double {
            let c = Double(channel) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    var isReadable: Bool { luminance >= Self.minimumLuminance }

    /// This color, or the least lightened version of it (mixed toward white) that's readable on black.
    var readable: TextColor {
        guard !isReadable else { return self }
        var low = 0.0, high = 1.0
        for _ in 0..<16 {
            let mid = (low + high) / 2
            if mixed(withWhite: mid).isReadable { high = mid } else { low = mid }
        }
        return mixed(withWhite: high)
    }

    private func mixed(withWhite amount: Double) -> TextColor {
        func mix(_ c: Int) -> Int { Int((Double(c) + (255 - Double(c)) * amount).rounded(.up)) }
        return TextColor(red: mix(red), green: mix(green), blue: mix(blue))
    }

    /// The same color faded, for text in panes that aren't selected, so the selected pane stands
    /// out without any lines or borders. `strength` runs from 100 (exactly this color) to 0
    /// (faded all the way to the black background); in between it's dimmer and a little less
    /// saturated.
    func faded(strength: Double) -> NSColor {
        let t = CGFloat(min(max(strength.isFinite ? strength : 100, 0), 100) / 100)
        let srgb = nsColor
        let gray = 0.2126 * srgb.redComponent + 0.7152 * srgb.greenComponent + 0.0722 * srgb.blueComponent
        let desaturate = 0.6 * (1 - t)
        func fade(_ c: CGFloat) -> CGFloat { (c * (1 - desaturate) + gray * desaturate) * t }
        return NSColor(srgbRed: fade(srgb.redComponent), green: fade(srgb.greenComponent),
                       blue: fade(srgb.blueComponent), alpha: 1)
    }

    /// The colors of the themes Rabbit had before 0.14.0, so a theme chosen then carries over.
    static func formerTheme(_ id: String?) -> TextColor? {
        switch id {
        case "amber": return TextColor(red: 0xFF, green: 0xB5, blue: 0x00)
        case "ice": return TextColor(red: 0x73, green: 0xD1, blue: 0xFF)
        case "white": return TextColor(red: 0xEB, green: 0xEB, blue: 0xE6)
        default: return nil
        }
    }
}
