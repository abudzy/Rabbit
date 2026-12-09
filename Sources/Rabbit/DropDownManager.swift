import AppKit

/// One drop-down per display. The hotkey toggles the drop-down on the display the mouse is on,
/// so each monitor can have its own Rabbit open at the same time, each with its own tabs.
///
/// Unplugging a monitor hides its drop-down but doesn't end its shells (a long build isn't
/// killed by undocking); they come back when that monitor reconnects. The menu bar menu
/// always lists them and can end them, so nothing keeps running unnoticed.
@MainActor
final class DropDownManager {
    private var dropDowns: [CGDirectDisplayID: DropDownController] = [:]
    /// The drop-down you're typing in, or used last (while Preferences or another app is in front).
    private weak var highlighted: DropDownController?
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        })
    }

    // MARK: Actions

    /// Shows or hides the drop-down on the display under the mouse.
    func toggleOnMouseDisplay() {
        guard let screen = screenUnderMouse(), let id = screen.displayID else { return }
        dropDown(for: id).toggle()
    }

    /// The drop-down that has keyboard focus, if any. One that is sliding away no longer
    /// counts, so a ⌘W or ⌘` meant for the app underneath can't act on its panes.
    var focused: DropDownController? {
        dropDowns.values.first { $0.hasFocus && $0.isShown }
    }

    /// True while any drop-down's window has the keyboard, including during the slide away
    /// (for Secure Keyboard Entry, which must not switch off early).
    private var anyHasKeyboard: Bool {
        dropDowns.values.contains { $0.hasFocus }
    }

    func applySettings() {
        dropDowns.values.forEach { $0.applySettings() }
    }

    /// How many panes, on every display (unplugged ones too), have a program running.
    var runningJobCount: Int {
        dropDowns.values.reduce(0) { $0 + $1.panes.runningJobCount }
    }

    /// Every shell on every display, unplugged ones too.
    var allSessions: [TerminalSession] { dropDowns.values.flatMap { $0.panes.allSessions } }

    func shutdown() {
        dropDowns.values.forEach { $0.shutdown() }
        dropDowns.removeAll()
    }

    // MARK: Internals

    private func dropDown(for id: CGDirectDisplayID) -> DropDownController {
        if let existing = dropDowns[id] {
            return existing
        }
        let dropDown = DropDownController(displayID: id)
        dropDown.panes.isHighlighted = false   // lights up when it gets the focus
        dropDown.onHidden = { [weak self] hidden, hadFocus in self?.dropDownHidden(hidden, hadFocus: hadFocus) }
        dropDown.onFocusChanged = { [weak self] in
            self?.updateHighlight()
            self?.updateSecureKeyboardEntry()
        }
        dropDowns[id] = dropDown
        return dropDown
    }

    /// After one drop-down slides away: if another is still open, give it focus; otherwise
    /// hand focus back to whatever app was in front before. Only when the hidden one had the
    /// keyboard: a drop-down hidden while you type in another app (its monitor unplugged, or
    /// the shortcut pressed over an unfocused one) must never pull the keyboard into a shell.
    private func dropDownHidden(_ hidden: DropDownController, hadFocus: Bool) {
        guard hadFocus else { return }
        if let stillOpen = dropDowns.values.first(where: { $0 !== hidden && $0.isShown }) {
            stillOpen.focus()
        } else {
            NSApp.hide(nil)
        }
    }

    /// Only one pane across all monitors looks selected: the one in the drop-down with the focus.
    /// When focus moves to Preferences or another app, the drop-down used last keeps it.
    private func updateHighlight() {
        if let focused {
            highlighted = focused
        }
        for dropDown in dropDowns.values {
            dropDown.panes.isHighlighted = dropDown === highlighted
            // Programs get mouse clicks, movement and scrolling only in the drop-down you're using.
            dropDown.panes.mouseReporting = dropDown.hasFocus
        }
    }

    /// Secure Keyboard Entry is on whenever any drop-down has focus. Checked on the next run
    /// loop pass, when macOS has settled which window is key, so moving focus from one
    /// drop-down to another never leaves a gap.
    private func updateSecureKeyboardEntry() {
        if anyHasKeyboard {
            Security.setSecureKeyboardEntry(true)   // on at once; only turning it off waits
            return
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            Security.setSecureKeyboardEntry(self.anyHasKeyboard)
        }
    }

    private func screensChanged() {
        for dropDown in dropDowns.values {
            if dropDown.screen == nil {
                dropDown.hide(animated: false)   // display unplugged: shells keep running, window hides
            } else {
                dropDown.applySettings()         // display resized or rearranged: re-fit
            }
        }
    }

    private func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }
}
