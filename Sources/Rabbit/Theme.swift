import AppKit
import SwiftTerm

/// The colors drawn from the text color chosen in Preferences: one color on black, like a
/// monochrome CRT. `id` changes whenever the color does, so views know to redraw.
struct ColorTheme {
    let id: String
    /// Text, cursor and tab accents in the selected pane.
    let text: NSColor
    /// Text in panes that aren't selected: the same color, faded.
    let inactiveText: NSColor

    init(_ color: TextColor, inactiveStrength: Double) {
        id = "\(color.hex)-\(Int(inactiveStrength))"
        text = color.nsColor
        inactiveText = color.faded(strength: inactiveStrength)
    }
}

/// The look of a monochrome CRT: the chosen text color on black, block cursor.
enum Theme {
    static let background = NSColor.black

    /// SF Mono, Apple's monospaced system font (as in Terminal.app and Xcode), at a fixed 12 pt.
    static var font: NSFont { .monospacedSystemFont(ofSize: CGFloat(Settings.fontSize), weight: .regular) }

    @MainActor
    static func apply(to view: TerminalView, opacity: Double) {
        view.font = font
        view.nativeBackgroundColor = background
        view.backgroundOpacity = CGFloat(opacity)
        applyTextColor(to: view, selected: true)
    }

    /// The text color for the selected pane, its faded version for the others.
    @MainActor
    static func applyTextColor(to view: TerminalView, selected: Bool) {
        let theme = Settings.theme
        let color = selected ? theme.text : theme.inactiveText
        view.nativeForegroundColor = color
        view.caretColor = color
        view.selectedTextBackgroundColor = theme.text.withAlphaComponent(0.35)
    }
}
