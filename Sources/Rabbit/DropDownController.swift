import AppKit

extension NSWindow.Level {
    /// The drop-down floats over every other app's windows. Rabbit's own Preferences and About
    /// windows go just above it (menus and alerts are higher still).
    static let dropDown = NSWindow.Level.floating
    static let aboveDropDown = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
}

/// Borderless panel that can still take keyboard focus. It's a non-activating panel (like
/// Spotlight's): it takes the keyboard the moment it's shown, even when macOS declines to bring
/// Rabbit to the front (since macOS 14 `NSApp.activate()` is only a request, and the frontmost
/// app can keep the keyboard, so at launch ⌘W went to whatever app was in front).
final class DropDownPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// Rabbit's shortcuts (⌘W, ⌘`, ⌘1–⌘4, ⌘C, ⌘V…) live in its main menu. While this panel has the
    /// keyboard but Rabbit isn't the active app, AppKit may not consult that menu, so the panel
    /// asks it directly once the terminal has passed on the key.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        guard !NSApp.isActive, isKeyWindow else { return false }
        return NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false
    }

    /// When this window last became key, on the clock NSEvent timestamps use (seconds since the
    /// Mac started); infinity while it isn't key.
    private(set) var keySince: TimeInterval = .infinity

    override func becomeKey() {
        super.becomeKey()
        keySince = ProcessInfo.processInfo.systemUptime
    }

    override func resignKey() {
        super.resignKey()
        keySince = .infinity
    }

    /// A click or key press in this panel makes Rabbit the active app. The panel doesn't
    /// activate Rabbit on its own (it's non-activating), so after you'd been in another app,
    /// clicking back into a drop-down gave it the keyboard while Rabbit stayed in the
    /// background, and the scroll wheel (which only works while Rabbit is active) did nothing.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown:
            if !NSApp.isActive { NSApp.activate() }
        default:
            break
        }
        // ⌘` is caught here by its physical key, before AppKit's own ⌘` ("next window") or the
        // keyboard layout can claim it.
        if event.type == .keyDown, event.keyCode == 50,
           event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .numericPad, .function]) == .command {
            NSApp.sendAction(#selector(AppDelegate.nextTab), to: NSApp.delegate, from: nil)
            return
        }
        super.sendEvent(event)
    }

    /// True for a click pressed before this window became key: the click that brought it
    /// forward (from another monitor, or with Rabbit in the background). Decided by time, so it
    /// holds whatever order macOS delivers the activation and the click in.
    func isActivatingClick(_ event: NSEvent) -> Bool {
        event.timestamp <= keySince
    }
}

extension NSScreen {
    /// The display this screen shows, stable for as long as the display stays connected.
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

/// One Guake-style drop-down, belonging to one display. It slides down from the top of
/// that display and back up, and has its own tabs and shells.
@MainActor
final class DropDownController: NSObject, NSWindowDelegate {
    let displayID: CGDirectDisplayID
    let panes = PanesController()
    /// The blur, the terminal and its soft bottom edge: the window's whole content.
    private let backdrop: DropDownBackdrop
    private var panel: DropDownPanel
    /// True from the moment the drop-down starts sliding away until it's shown again.
    private var hiding = false
    /// True while the pointer is over the soft fade below the terminal.
    private var pointerOverFade = false
    private var fadeWatch: Timer?
    /// The screen-sharing state last given to `panel` (nil: none yet).
    private var appliedSharing: NSWindow.SharingType?
    private(set) var isShown = false
    private var animating = false

    /// Called after the drop-down has slid away, so the manager can decide where focus goes.
    /// Called once a drop-down is hidden, with whether it had the keyboard when hiding began.
    var onHidden: ((DropDownController, Bool) -> Void)?
    /// Called whenever this drop-down gains or loses keyboard focus.
    var onFocusChanged: (() -> Void)?

    /// Quick: a fast window shade with a fade, never something you wait for.
    private static let showDuration: TimeInterval = 0.16
    private static let hideDuration: TimeInterval = 0.13
    private static var animationDuration: TimeInterval { max(showDuration, hideDuration) }

    init(displayID: CGDirectDisplayID) {
        self.displayID = displayID
        panel = Self.makePanel()
        backdrop = DropDownBackdrop(terminal: panes.view)
        super.init()
        panel.contentView = backdrop
        panel.delegate = self
        backdrop.onPointerEnteredFade = { [weak self] in self?.pointerEnteredFade() }
        applyWindowSettings()
    }

    private static func makePanel() -> DropDownPanel {
        let panel = DropDownPanel(contentRect: NSRect(x: 0, y: 0, width: 900, height: 400),
                                  styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered,
                                  defer: false)
        panel.isOpaque = false               // needed for background transparency
        panel.backgroundColor = .clear
        panel.hasShadow = false              // a shadow would draw a line under the soft bottom edge
        panel.level = .dropDown
        // .transient: left out of Mission Control and App Exposé, whose thumbnails are drawn by
        // the Dock and might not honor hiding from screen sharing.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false           // never let macOS "Resume" save this window (or a snapshot of it) to disk
        return panel
    }

    /// The backdrop, and whether screen sharing, recordings and screenshots can see the drop-down.
    private func applyWindowSettings() {
        let sharing: NSWindow.SharingType = Settings.hideFromScreenSharing ? .none : .readOnly
        if sharing == .none, appliedSharing == .readOnly {
            // AppKit can't hide a window again once it has been shared: after .none, then
            // .readOnly, setting .none again is silently ignored (macOS 27). So the drop-down
            // gets a fresh window, which starts out hidden.
            guard !animating else {
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.animationDuration + 0.05) { [weak self] in
                    self?.applyWindowSettings()
                }
                return
            }
            replacePanel()
        }
        if sharing != appliedSharing {
            panel.sharingType = sharing
            appliedSharing = sharing
        }
        backdrop.applySettings()
    }

    /// True when the window server itself has the drop-down marked as not capturable. Asks
    /// about this one window only.
    private func windowServerHidesPanel() -> Bool {
        guard panel.windowNumber > 0 else { return false }
        var ids: [UnsafeRawPointer?] = [UnsafeRawPointer(bitPattern: panel.windowNumber)]
        guard let array = CFArrayCreate(nil, &ids, 1, nil),
              let info = CGWindowListCreateDescriptionFromArray(array) as? [[String: Any]] else { return false }
        return (info.first?[kCGWindowSharingState as String] as? Int) == 0
    }

    // MARK: Clicks that should reach the windows below

    /// Clicks go to the windows below while the drop-down is sliding away, and while the pointer
    /// is over the soft fade (which looks like the window underneath, so a click there must not
    /// pull the keyboard into the terminal).
    private func updateMouseHandling() {
        panel.ignoresMouseEvents = hiding || pointerOverFade
    }

    /// The soft fade, in screen coordinates (nil when it's off).
    private var fadeRectOnScreen: NSRect? {
        guard let band = backdrop.fadeFrame else { return nil }
        return panel.convertToScreen(backdrop.convert(band, to: nil))
    }

    /// The pointer moved onto the fade. While the window ignores the mouse it gets no more mouse
    /// events, so a short timer watches for the pointer leaving the fade again.
    /// Not while a mouse button is held: something dragged up through the fade (a screenshot
    /// thumbnail, a file) must still find the terminal, and a window that ignores the mouse
    /// can't take a drop.
    private func pointerEnteredFade() {
        guard !pointerOverFade, NSEvent.pressedMouseButtons == 0 else { return }
        pointerOverFade = true
        updateMouseHandling()
        fadeWatch?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPointerStillOverFade() }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeWatch = timer
    }

    /// Exposed for tests: re-evaluates whether `point` (screen coordinates) is over the fade.
    func checkPointerStillOverFade(at point: NSPoint = NSEvent.mouseLocation) {
        if let fade = fadeRectOnScreen, fade.contains(point), isShown {
            if !pointerOverFade { pointerEnteredFade() }
            return
        }
        pointerOverFade = false
        fadeWatch?.invalidate()
        fadeWatch = nil
        updateMouseHandling()
    }

    /// Moves the tabs (and their shells) into a fresh window and closes the old one.
    private func replacePanel() {
        let old = panel
        let wasVisible = old.isVisible
        let wasKey = old.isKeyWindow
        let frame = old.frame
        old.delegate = nil
        old.contentView = NSView()
        old.orderOut(nil)
        old.close()

        panel = Self.makePanel()
        panel.sharingType = .none            // before it's ever on screen
        appliedSharing = NSWindow.SharingType.none
        panel.setFrame(frame, display: false)  // before the tabs move in, so shells aren't resized
        panel.contentView = backdrop
        panel.delegate = self
        updateMouseHandling()
        if let active = panes.activeTerminalView {
            panel.makeFirstResponder(active)   // so typing works as soon as it's key again
        }
        if wasVisible {
            if wasKey {
                panel.makeKeyAndOrderFront(nil)
            } else {
                panel.orderFront(nil)
            }
        }
        onFocusChanged?()
    }

    /// True when this drop-down has keyboard focus (so tab and pane shortcuts apply to it).
    var hasFocus: Bool { panel.isKeyWindow }

    /// The screen for this drop-down's display, or nil while that display is disconnected.
    var screen: NSScreen? {
        NSScreen.screens.first { $0.displayID == displayID }
    }

    /// Shows the drop-down, or hides it.
    func toggle() {
        guard !animating else { return }
        if isShown { hide() } else { show() }
    }

    /// Slides down like a window shade while fading in. Stays until it's hidden on purpose
    /// (the shortcut or the menu bar menu): clicking the menu bar, another app or another
    /// window never hides it.
    func show() {
        guard !isShown, let screen else { return }
        if Settings.hideFromScreenSharing, !windowServerHidesPanel() {
            replacePanel()                   // belt and braces, should AppKit ever not apply it
        }
        panel.alphaValue = 0
        panel.setFrame(frame(on: screen), display: false)
        hiding = false
        updateMouseHandling()
        focus()
        checkPointerStillOverFade()      // the pointer may already be resting over the fade

        animating = true
        isShown = true
        // focus() above made the panel key while it didn't count as shown yet, so the manager
        // saw no focused drop-down and left this one unhighlighted (faded text in the first
        // terminal after launch). Tell it again now that it's shown.
        onFocusChanged?()
        slideContents(down: true, duration: Self.showDuration)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.showDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.animating = false
                if self.isShown { self.panel.alphaValue = 1 }
                self.panes.beginIfNeeded()
            }
        })
    }

    /// The window shade: the contents slide down from (or up into) the top edge of the window,
    /// which itself stays put. macOS won't place a window behind the menu bar, so moving the
    /// window can't do this, and the terminal is never resized, so shells get no resize
    /// signals while it moves. With "Reduce motion" on in macOS, it only fades.
    private func slideContents(down: Bool, duration: TimeInterval) {
        guard let layer = backdrop.shade.layer else { return }
        layer.removeAnimation(forKey: Self.shadeKey)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let offscreen = panel.frame.height   // moved up by the full height: hidden above the top
        let slide = CABasicAnimation(keyPath: "transform.translation.y")
        slide.fromValue = down ? offscreen : 0
        slide.toValue = down ? 0 : offscreen
        slide.duration = duration
        slide.timingFunction = CAMediaTimingFunction(name: down ? .easeOut : .easeIn)
        if !down {
            slide.fillMode = .forwards          // stay hidden until the window is removed
            slide.isRemovedOnCompletion = false
        }
        layer.add(slide, forKey: Self.shadeKey)
    }

    private static let shadeKey = "rabbit.shade"

    /// Slides the drop-down away. With `animated: false` it just disappears (used when
    /// its display is disconnected and there's nowhere to animate).
    func hide(animated: Bool = true) {
        guard isShown else { return }
        isShown = false
        let hadFocus = panel.isKeyWindow
        // From now on nothing typed or clicked goes into the terminal: keys and clicks meant for
        // the app underneath shouldn't land in the shell while the drop-down slides away.
        hiding = true
        panel.makeFirstResponder(nil)
        fadeWatch?.invalidate()
        fadeWatch = nil
        pointerOverFade = false
        updateMouseHandling()

        guard animated, screen != nil else {
            panel.orderOut(nil)
            backdrop.shade.layer?.removeAnimation(forKey: Self.shadeKey)
            panel.alphaValue = 1
            animating = false
            onHidden?(self, hadFocus)
            return
        }

        animating = true
        slideContents(down: false, duration: Self.hideDuration)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.hideDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.animating = false
                guard !self.isShown else { return }   // shown again before the slide finished
                self.panel.orderOut(nil)
                self.backdrop.shade.layer?.removeAnimation(forKey: Self.shadeKey)
                self.onHidden?(self, hadFocus)
            }
        })
    }

    /// Brings this drop-down to the front with keyboard focus.
    func focus() {
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        if let active = panes.activeTerminalView {
            panel.makeFirstResponder(active)
        }
    }

    /// Re-applies the settings (after a settings change) and re-fits the window to its display
    /// (after a resolution or arrangement change).
    func applySettings() {
        panes.applySettings()
        applyWindowSettings()
        if isShown, !animating, let screen {
            panel.setFrame(frame(on: screen), display: true, animate: false)
        }
    }

    /// Ends every shell in this drop-down and removes its window.
    func shutdown() {
        panes.shutdown()
        panel.orderOut(nil)
        isShown = false
    }

    // MARK: Geometry

    /// Full width of the display, pinned under the menu bar: the terminal gets `heightPercent`
    /// of the usable height, and the soft bottom edge goes below it (within the screen).
    private func frame(on screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        let terminal = (visible.height * Settings.heightPercent / 100).rounded()
        let height = min(visible.height, terminal + DropDownBackdrop.fadeHeight)
        return NSRect(x: visible.minX, y: visible.maxY - height, width: visible.width, height: height)
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        onFocusChanged?()
    }

    func windowDidResignKey(_ notification: Notification) {
        onFocusChanged?()
    }
}
