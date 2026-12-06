import AppKit
import SwiftTerm

/// Cleans clipboard text before it reaches the shell, silently: no dialog.
///
/// Defends against "pastejacking" (a web page making text *look* like one harmless command
/// while the clipboard holds something else) by dropping what you can't see:
///  - control characters (terminal escape codes, backspaces, ^A/^K/^Y line-editor keys)
///  - invisible or direction-changing Unicode (zero-width characters, right-to-left overrides,
///    "tag" characters), except the joiners and selectors inside an emoji
/// Line breaks and tabs are kept. Shells that turn on bracketed paste (zsh does) don't run a
/// pasted line break until you press Return.
enum PasteGuard {
    /// Pastes larger than this are refused: nobody types that into a shell, and copies of it
    /// would cost Rabbit (and every shell in it) a lot of memory.
    static let maximumPasteBytes = 4 * 1024 * 1024

    /// The text without control characters and invisible / direction-changing characters.
    /// Tabs and line breaks are kept, and so are the zero-width joiners, variation selectors and
    /// tag characters that are part of an emoji (👨‍👩‍👧, ❤️, the Scotland flag).
    static func cleaned(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for character in text {
            let scalars = character.unicodeScalars
            let emoji = isEmoji(character)
            for scalar in scalars where !isControl(scalar) {
                if isHidden(scalar), !(emoji && isEmojiPart(scalar)) { continue }
                result.append(scalar)
            }
        }
        return String(result)
    }

    /// A character drawn as an emoji (a pictograph, possibly with joiners and modifiers), not a
    /// letter or digit that happens to have a joiner after it.
    private static func isEmoji(_ character: Character) -> Bool {
        guard let first = character.unicodeScalars.first else { return false }
        if first.value == 0x1F3F4 { return true }          // black flag: tag sequences (🏴󠁧󠁢󠁳󠁣󠁴󠁿)
        guard first.properties.isEmoji else { return false }
        if first.value > 0x7F { return true }
        return character.unicodeScalars.contains { $0.value == 0x20E3 }   // keycaps: 1️⃣ #️⃣
    }

    /// Invisible characters that belong inside an emoji.
    private static func isEmojiPart(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x200D, 0xFE0E, 0xFE0F, 0xE0020...0xE007F: return true
        default: return false
        }
    }

    /// A file path escaped for the shell the way Terminal.app does for a dragged file: every
    /// character outside letters, digits and `._/-+@%,:=` gets a backslash. Nil for a path with
    /// control or invisible characters, which can't be shown or typed safely.
    static func shellEscaped(_ path: String) -> String? {
        var output = ""
        for scalar in path.unicodeScalars {
            if isControl(scalar) || isHidden(scalar) || scalar == "\n" || scalar == "\r" || scalar == "\t" {
                return nil
            }
            if CharacterSet.alphanumerics.contains(scalar) || "._/-+@%,:=".unicodeScalars.contains(scalar) {
                output.unicodeScalars.append(scalar)
            } else {
                output += "\\"
                output.unicodeScalars.append(scalar)
            }
        }
        return output.isEmpty ? nil : output
    }

    // MARK: Character classes

    /// C0 controls except tab / LF / CR, DEL, and C1 controls.
    static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        if v == 0x09 || v == 0x0A || v == 0x0D { return false }
        return v < 0x20 || v == 0x7F || (0x80...0x9F).contains(v)
    }

    /// Invisible, zero-width, and text-direction characters: the list below, plus anything
    /// Unicode itself marks as invisible (default-ignorable, format characters, and the line /
    /// paragraph separators U+2028 / U+2029), so characters missing from the list are caught too.
    static func isHidden(_ scalar: Unicode.Scalar) -> Bool {
        let properties = scalar.properties
        if properties.isDefaultIgnorableCodePoint { return true }
        switch properties.generalCategory {
        case .format, .lineSeparator, .paragraphSeparator:
            return true
        default:
            break
        }
        switch scalar.value {
        case 0x00AD,                // soft hyphen
             0x034F,                // combining grapheme joiner
             0x061C,                // Arabic letter mark
             0x115F, 0x1160,        // Hangul fillers
             0x17B4, 0x17B5,        // Khmer invisible vowels
             0x180E,                // Mongolian vowel separator
             0x200B...0x200F,       // zero-width space/joiners, LRM, RLM
             0x202A...0x202E,       // bidirectional embeddings and overrides
             0x2060...0x2064,       // word joiner, invisible operators
             0x2066...0x2069,       // bidirectional isolates
             0x206A...0x206F,       // deprecated format characters
             0x3164,                // Hangul filler
             0xFE00...0xFE0F,       // variation selectors
             0xFEFF,                // zero-width no-break space / BOM
             0xFFA0,                // halfwidth Hangul filler
             0xE0000...0xE007F,     // tag characters ("ASCII smuggling")
             0xE0100...0xE01EF:     // variation selectors supplement
            return true
        default:
            return false
        }
    }
}

/// The terminal view Rabbit uses: SwiftTerm's local-process view with paste protection.
final class RabbitTerminalView: LocalProcessTerminalView {

    /// Called when this terminal is clicked, so its tab can mark this pane as selected.
    var onMouseDown: (() -> Void)?

    /// True from a click that only brought the window forward until its mouse-up.
    private var ignoringClick = false

    // MARK: Visual bell

    /// At most two flashes a second, however fast a program rings the bell (accessibility
    /// guidance is no more than three flashes a second), so output can't strobe the screen.
    static let bellInterval: CFTimeInterval = 0.5
    private var lastBellFlash: CFTimeInterval = -.infinity
    /// How many flashes this pane has shown (for tests).
    private(set) var bellFlashes = 0

    /// A brief, soft flash of the pane in its text color.
    func flashBell() {
        let now = CACurrentMediaTime()
        guard now - lastBellFlash >= Self.bellInterval, let layer else { return }
        lastBellFlash = now
        bellFlashes += 1
        let flash = CALayer()
        flash.name = "rabbit.bell"
        flash.frame = bounds
        flash.backgroundColor = nativeForegroundColor.cgColor
        flash.opacity = 0
        layer.addSublayer(flash)
        CATransaction.begin()
        CATransaction.setCompletionBlock { flash.removeFromSuperlayer() }
        let animation = CAKeyframeAnimation(keyPath: "opacity")
        animation.values = [0.0, 0.25, 0.0]
        animation.keyTimes = [0, 0.3, 1]
        animation.duration = 0.2
        flash.add(animation, forKey: "flash")
        CATransaction.commit()
    }

    /// One click is enough to select a pane in a drop-down that isn't in front (e.g. on another
    /// monitor), instead of one click to bring the window forward and a second for the pane.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        onMouseDown?()
        if let panel = window as? DropDownPanel, panel.isActivatingClick(event) {
            // The click that brought the window forward selects this pane but isn't passed to
            // the program, so a click meant to focus can't also press something in a program
            // that uses the mouse (htop, mc, vim). Every later click works as usual.
            ignoringClick = true
            window?.makeFirstResponder(self)
            return
        }
        ignoringClick = false
        super.mouseDown(with: event)
    }

    /// True while this pane's drop-down has the keyboard and Rabbit is the active app.
    private var isFocused: Bool { window?.isKeyWindow == true && NSApp.isActive }

    /// Right and middle clicks reach the program only while focused, so a drop-down in the
    /// background never passes them on (nor scrolling, below).
    override func rightMouseDown(with event: NSEvent) {
        guard isFocused else { return }
        super.rightMouseDown(with: event)
    }

    override func otherMouseDown(with event: NSEvent) {
        guard isFocused else { return }
        super.otherMouseDown(with: event)
    }

    /// The wheel (or two-finger trackpad scroll) always scrolls the terminal under the pointer,
    /// focused or not, like any Mac window. It used to work only while Rabbit was the active
    /// app, but the drop-down is a non-activating panel: it often has the keyboard while macOS
    /// still says Rabbit is in the background (activating is only a request since macOS 14), so
    /// scrolling up through Claude Code's output often did nothing.
    /// A program that reads the mouse gets the wheel here too, even when this drop-down isn't
    /// focused; clicks still reach a program only while focused. (The wheel never becomes arrow
    /// keys: Rabbit's SwiftTerm keeps alternate scroll mode off, so scrolling can't walk
    /// through Claude Code's earlier prompts.)
    override func scrollWheel(with event: NSEvent) {
        let reporting = allowMouseReporting
        if !reporting { allowMouseReporting = true }
        defer { if !reporting { allowMouseReporting = false } }
        super.scrollWheel(with: event)
    }

    /// No Look Up (force click / three-finger tap): it would hand terminal text to a system panel
    /// that isn't hidden from screen sharing and may look things up online.
    override func quickLook(with event: NSEvent) {}

    /// ⌘C stays on this Mac: not sent to your other devices through Universal Clipboard. And it
    /// copies only what can be seen: control characters, DEL and invisible tag characters a
    /// program printed are left out (pasted elsewhere, a DEL erases what came before it).
    override func copy(_ sender: Any) {
        guard let selected = getSelection(), case let text = Self.visibleText(selected), !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        pasteboard.setString(text, forType: .string)
    }

    /// The text without C0 controls (tab and line breaks kept), DEL, C1 controls, and tag
    /// characters (U+E0000–E007F) outside a flag emoji (🏴 + tags, e.g. the Scotland flag).
    static func visibleText(_ text: String) -> String {
        var result = ""
        for character in text {
            let scalars = character.unicodeScalars
            if scalars.first?.value == 0x1F3F4 {
                result.append(character)
                continue
            }
            for scalar in scalars {
                let v = scalar.value
                let control = (v < 0x20 && v != 0x09 && v != 0x0A && v != 0x0D) || v == 0x7F || (0x80...0x9F).contains(v)
                let tag = (0xE0000...0xE007F).contains(v)
                if !control && !tag { result.unicodeScalars.append(scalar) }
            }
        }
        return result
    }

    override func mouseDragged(with event: NSEvent) {
        guard !ignoringClick else { return }
        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        guard !ignoringClick else {
            ignoringClick = false
            return
        }
        // Only a single click opens a link: double- and triple-clicks select a word or line, so
        // they mustn't open it again (once per click) on the way.
        guard event.clickCount > 1, linkHighlightMode == .hover else {
            super.mouseUp(with: event)
            return
        }
        linkHighlightMode = .hoverWithModifier
        defer { linkHighlightMode = .hover }
        super.mouseUp(with: event)
    }

    /// ⌘V and Edit ▸ Paste land here, and never ask anything:
    ///  - files copied in Finder paste as their paths, escaped for the shell
    ///  - text pastes cleaned of control and invisible characters (see PasteGuard)
    ///  - an image (a screenshot copied with ⌃⇧⌘4, an image copied in a browser or Preview) is
    ///    saved as a private PNG and its path pasted, so programs that take image paths
    ///    (Claude Code, for one) can attach it
    override func paste(_ sender: Any) {
        insert(from: NSPasteboard.general, imagesBeforeText: false)
    }

    // MARK: Drag and drop

    /// What a drop can bring: files (Finder, the screenshot thumbnail), images (a browser,
    /// Preview), or text.
    static let droppedTypes: [NSPasteboard.PasteboardType] =
        [.fileURL] + PastedImage.types + [.string]

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { registerForDraggedTypes(Self.droppedTypes) }
    }

    private func canAccept(_ sender: NSDraggingInfo) -> Bool {
        if sender.draggingSource as AnyObject? === self { return false }   // a selection dragged onto itself
        return sender.draggingPasteboard.availableType(from: Self.droppedTypes) != nil
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        canAccept(sender) ? .copy : []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        canAccept(sender) ? .copy : []
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        canAccept(sender)
    }

    /// A drop is typed in like a paste, into the pane it was dropped on, which becomes the
    /// selected pane. A dragged image becomes a private PNG path before any text that came with
    /// it (a browser adds the image's web address as text).
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard canAccept(sender) else { return false }
        onMouseDown?()
        window?.makeFirstResponder(self)
        return insert(from: sender.draggingPasteboard, imagesBeforeText: true)
    }

    /// Pasteboard types a drag carries when its file is only promised: the source app writes it
    /// somewhere temporary and may move or delete it at any time (the screenshot thumbnail).
    static let filePromiseTypes: [NSPasteboard.PasteboardType] = [
        NSPasteboard.PasteboardType("com.apple.NSFilePromiseItemMetaData"),
        NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-url"),
        NSPasteboard.PasteboardType("com.apple.pasteboard.NSFilePromiseID"),
    ]

    /// True when the image itself should be saved instead of typing the file's path: the file is
    /// only promised, or isn't there. The screenshot thumbnail's drag points at a file in a
    /// temporary folder (TemporaryItems/NSIRD_screencaptureui_…) that macOS deletes once the
    /// screenshot moves to the Desktop, often before a program reads the path, and sooner still
    /// when the thumbnail is dragged to another display. Its own image data doesn't go away.
    static func prefersImageData(_ pasteboard: NSPasteboard, urls: [URL]) -> Bool {
        guard PastedImage.isAvailable(on: pasteboard) else { return false }
        if pasteboard.availableType(from: filePromiseTypes) != nil { return true }
        if urls.contains(where: { $0.path.contains("/TemporaryItems/NSIRD_") }) { return true }
        return urls.contains { !FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Types what the pasteboard holds: file paths, cleaned text, or a saved image's path.
    @discardableResult
    private func insert(from pasteboard: NSPasteboard, imagesBeforeText: Bool) -> Bool {
        let fileURLs = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if Self.prefersImageData(pasteboard, urls: fileURLs) {
            return insertImage(from: pasteboard)
        }
        if case let urls = fileURLs, !urls.isEmpty {
            let paths = urls.map { PasteGuard.shellEscaped($0.path) }
            guard !paths.contains(where: { $0 == nil }) else {
                NSSound.beep()                    // a file name with control or invisible characters
                return false
            }
            pasteText(paths.compactMap { $0 }.joined(separator: " ") + " ")
            return true
        }
        if imagesBeforeText, PastedImage.isAvailable(on: pasteboard) {
            return insertImage(from: pasteboard)
        }
        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            guard text.utf8.count <= PasteGuard.maximumPasteBytes else {
                NSSound.beep()                    // far more than anyone pastes into a shell
                return false
            }
            let cleaned = PasteGuard.cleaned(text)
            if !cleaned.isEmpty { pasteText(cleaned) }
            return !cleaned.isEmpty
        }
        if PastedImage.isAvailable(on: pasteboard) {
            return insertImage(from: pasteboard)
        }
        return false
    }

    private func insertImage(from pasteboard: NSPasteboard) -> Bool {
        guard let path = PastedImage.save(from: pasteboard), let escaped = PasteGuard.shellEscaped(path) else {
            NSSound.beep()
            return false
        }
        pasteText(escaped + " ")
        return true
    }
}
