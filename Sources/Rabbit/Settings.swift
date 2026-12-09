import Carbon.HIToolbox
import Foundation

/// User preferences, stored in UserDefaults (~/Library/Preferences/<bundle id>.plist).
/// Every value is validated on read and write so a bad or hand-edited value can never
/// make the window invisible, larger than the screen, or register a nonsense hotkey.
///
/// Only cosmetic and convenience choices are stored settings. Security behavior (Secure
/// Keyboard Entry, clipboard blocking, paste protection, disabled escape features)
/// is fixed and has no switch to turn it off. The one exception, hiding from screen
/// sharing, can be paused until Rabbit quits but is never stored, so it's on at every launch.
enum Settings {
    static let didChange = Notification.Name("RabbitSettingsDidChange")

    private enum Key {
        static let opacity = "backgroundOpacity"
        static let heightPercent = "heightPercent"
        static let textColor = "textColor"
        static let formerTheme = "colorTheme"   // before 0.14.0: one of four built-in themes
        static let hotKeyCode = "hotKeyCode"
        static let hotKeyModifiers = "hotKeyModifiers"
        static let hotKeyDisplay = "hotKeyDisplay"
        static let pulseTabs = "pulseTabs"
        /// Settings removed in 0.31.0 and 0.35.0 (now fixed); cleared from the preferences file at launch.
        static let removed = ["backgroundBlur", "inactivePaneTextStrength", "optionAsMetaKey", "blinkingCursor",
                              "softBottomEdge", "visualBell", "keepAboveOtherWindows", "fontFamily", "fontSize"]
    }

    static let opacityRange: ClosedRange<Double> = 0.30...1.0
    static let heightRange: ClosedRange<Double> = 20...100

    /// Default hotkey: Command + Escape, next to ⌘` (tabs) and ⌘W (window) under the same hand.
    /// macOS itself doesn't use it, and plain Esc still goes to the terminal.
    static let defaultHotKey = HotKeyCombo(keyCode: kVK_Escape, modifiers: cmdKey)

    private static var store: UserDefaults { .standard }

    static func registerDefaults() {
        // A theme chosen before 0.14.0 becomes the text color it had.
        if store.object(forKey: Key.formerTheme) != nil {
            if store.object(forKey: Key.textColor) == nil, let color = TextColor.formerTheme(store.string(forKey: Key.formerTheme)) {
                store.set(color.hex, forKey: Key.textColor)
            }
            store.removeObject(forKey: Key.formerTheme)
        }
        Key.removed.forEach(store.removeObject(forKey:))
        store.register(defaults: [
            Key.opacity: 0.55,
            Key.heightPercent: 30.0,
            Key.textColor: TextColor.phosphorGreen.hex,
            Key.pulseTabs: true,
            // AppKit adds Start Dictation and Emoji & Symbols to the Edit menu by itself.
            // Dictation can send what you say to Apple's servers; neither belongs in a terminal.
            "NSDisabledDictationMenuItem": true,
            "NSDisabledCharacterPaletteMenuItem": true,
        ])
    }

    /// Background opacity of the drop-down (text always stays fully opaque).
    static var opacity: Double {
        get { clamp(store.double(forKey: Key.opacity), to: opacityRange) }
        set { store.set(clamp(newValue, to: opacityRange), forKey: Key.opacity) }
    }

    /// How far down the screen the drop-down extends, as a percentage of the usable screen height.
    static var heightPercent: Double {
        get { clamp(store.double(forKey: Key.heightPercent), to: heightRange) }
        set { store.set(clamp(newValue, to: heightRange), forKey: Key.heightPercent) }
    }

    /// Terminal text size in points. Fixed.
    static let fontSize: Double = 12

    /// The terminal's text color (Phosphor Green unless changed). Always readable on black:
    /// anything too dark is lightened, and anything that isn't six hex digits is Phosphor Green.
    static var textColor: TextColor {
        get { (store.string(forKey: Key.textColor).flatMap(TextColor.init(hex:)) ?? .phosphorGreen).readable }
        set { store.set(newValue.readable.hex, forKey: Key.textColor) }
    }

    /// Whether a tab you're not looking at pulses when it prints something or rings the bell.
    static var pulseTabs: Bool {
        get { store.bool(forKey: Key.pulseTabs) }
        set { store.set(newValue, forKey: Key.pulseTabs) }
    }

    /// How strong text is in the panes you're not working in, in percent of the selected pane's.
    static let inactivePaneText: Double = 75

    /// The colors drawn from `textColor` and `inactivePaneText`.
    static var theme: ColorTheme { ColorTheme(textColor, inactiveStrength: inactivePaneText) }

    /// Keeps the drop-down (and Rabbit's warnings) out of screen
    /// sharing, screen recordings and screenshots. On at every launch: it can be turned off in
    /// Preferences to share the terminal on purpose, but that's never saved, so nothing on disk
    /// (a preferences file, `defaults write`) can switch it off.
    @MainActor static var hideFromScreenSharing = true

    /// The show/hide hotkey. Falls back to the default if what's stored isn't a valid combo.
    static var hotKey: HotKeyCombo {
        get {
            guard store.object(forKey: Key.hotKeyCode) != nil else { return defaultHotKey }
            let combo = HotKeyCombo(keyCode: store.integer(forKey: Key.hotKeyCode),
                                    modifiers: store.integer(forKey: Key.hotKeyModifiers))
            return combo.isValid ? combo : defaultHotKey
        }
        set {
            guard newValue.isValid else { return }
            store.set(newValue.keyCode, forKey: Key.hotKeyCode)
            store.set(newValue.modifiers, forKey: Key.hotKeyModifiers)
            store.removeObject(forKey: Key.hotKeyDisplay)   // older versions stored a label; it's worked out now
        }
    }

    /// Puts every stored preference back to its default (look, hotkey, pulsing tabs) and
    /// turns hiding from screen sharing back on. Open at login is a macOS login item, not a
    /// preference, so it's left as it is.
    @MainActor static func restoreDefaults() {
        for key in [Key.opacity, Key.heightPercent, Key.textColor, Key.formerTheme,
                    Key.hotKeyCode, Key.hotKeyModifiers, Key.hotKeyDisplay, Key.pulseTabs] {
            store.removeObject(forKey: key)
        }
        hideFromScreenSharing = true
    }

    static func notifyChanged() {
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.upperBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

/// A global hotkey: a virtual key code plus Carbon modifier flags.
struct HotKeyCombo: Equatable {
    let keyCode: Int
    let modifiers: Int

    static let allowedModifiers = cmdKey | shiftKey | optionKey | controlKey

    /// What the user sees, e.g. "⌘⎋" or "⌃⌥Space". Worked out from the key and modifiers, never
    /// stored on its own, so it can't disagree with the real shortcut.
    var display: String {
        var text = ""
        if modifiers & controlKey != 0 { text += "\u{2303}" }
        if modifiers & optionKey != 0 { text += "\u{2325}" }
        if modifiers & shiftKey != 0 { text += "\u{21E7}" }
        if modifiers & cmdKey != 0 { text += "\u{2318}" }
        return text + (Self.keyNames[keyCode] ?? "?")
    }

    /// A shortcut must use ⌘ or ⌃: ⌥ and ⇧ alone type characters on many keyboards (⌥L is @ on a
    /// German one), so they could turn ordinary typing into the shortcut. It must be a key named
    /// below, and not one of the everyday shortcuts apps and terminals rely on.
    var isValid: Bool {
        guard Self.keyNames[keyCode] != nil,
              modifiers & ~Self.allowedModifiers == 0,
              modifiers & (cmdKey | controlKey) != 0 else { return false }
        return !isReserved
    }

    /// ⌘C ⌘V ⌘X ⌘Z ⌘A ⌘Q ⌘W ⌘H ⌘M ⌘Tab ⌘Space, Rabbit's own ⌘` ⌘1–⌘4 ⌘S ⌘E ⌘F, and Control
    /// with a letter, [ \ ] or Space on its own (the terminal's own keys: ⌃C, ⌃D, ⌃R, ⌃W, Esc…).
    private var isReserved: Bool {
        let everyday = [kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_X, kVK_ANSI_Z, kVK_ANSI_A, kVK_ANSI_Q,
                        kVK_ANSI_W, kVK_ANSI_H, kVK_ANSI_M, kVK_Tab, kVK_Space,
                        kVK_ANSI_Grave, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4,
                        kVK_ANSI_S, kVK_ANSI_E, kVK_ANSI_F]
        if modifiers & ~shiftKey == cmdKey, everyday.contains(keyCode) { return true }
        let controlKeys = Self.letters + [kVK_ANSI_LeftBracket, kVK_ANSI_Backslash, kVK_ANSI_RightBracket, kVK_Space]
        if modifiers & ~shiftKey == controlKey, controlKeys.contains(keyCode) { return true }
        return false
    }

    private static let letters = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
                                  kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
                                  kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
                                  kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z]

    /// The keys a shortcut can use, named as on a US keyboard (by position, whatever the layout).
    static let keyNames: [Int: String] = {
        var names: [Int: String] = [
            kVK_Space: "Space", kVK_Escape: "\u{238B}", kVK_Return: "\u{21A9}", kVK_Tab: "\u{21E5}",
            kVK_Delete: "\u{232B}", kVK_ForwardDelete: "\u{2326}", kVK_LeftArrow: "\u{2190}",
            kVK_RightArrow: "\u{2192}", kVK_UpArrow: "\u{2191}", kVK_DownArrow: "\u{2193}",
            kVK_Home: "\u{2196}", kVK_End: "\u{2198}", kVK_PageUp: "\u{21DE}", kVK_PageDown: "\u{21DF}",
            kVK_ANSI_Grave: "`", kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[",
            kVK_ANSI_RightBracket: "]", kVK_ANSI_Backslash: "\\", kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'",
            kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".", kVK_ANSI_Slash: "/",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
            kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
        ]
        for (index, key) in letters.enumerated() {
            names[key] = String(UnicodeScalar(UInt8(65 + index)))
        }
        let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                            kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        for (index, key) in functionKeys.enumerated() {
            names[key] = "F\(index + 1)"
        }
        return names
    }()
}
