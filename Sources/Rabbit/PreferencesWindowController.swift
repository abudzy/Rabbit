import AppKit
import Carbon.HIToolbox
import ServiceManagement

/// A small preferences window. Changes apply immediately.
@MainActor
final class PreferencesWindowController: NSWindowController, NSWindowDelegate {
    private let opacitySlider = NSSlider()
    private let opacityValue = NSTextField(labelWithString: "")
    private let heightSlider = NSSlider()
    private let heightValue = NSTextField(labelWithString: "")
    private let hotKeyButton = NSButton(title: "", target: nil, action: nil)
    private let hotKeyResetButton = NSButton(title: "Reset", target: nil, action: nil)
    private let textColorButton = NSButton(title: "", target: nil, action: nil)
    private let textColorResetButton = NSButton(title: "Reset", target: nil, action: nil)
    private var colorPicker: ColorPickerSheet?
    private let restoreDefaultsButton = NSButton(title: "Restore Defaults\u{2026}", target: nil, action: nil)
    private let hideFromSharingCheckbox = NSButton(checkboxWithTitle: "Hide Rabbit from screen sharing, recordings and screenshots (on at every launch)", target: nil, action: nil)
    private let loginCheckbox = NSButton(checkboxWithTitle: "Open Rabbit at login", target: nil, action: nil)
    private let pulseTabsCheckbox = NSButton(checkboxWithTitle: "Pulse a tab when it has new output or rings the bell", target: nil, action: nil)
    private var hotKeyShortcutLabel: NSTextField?
    private var recorderMonitor: Any?
    private var settingsObserver: NSObjectProtocol?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 300),
                              styleMask: [.titled, .closable],
                              backing: .buffered,
                              defer: false)
        window.title = "Rabbit Preferences"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        // Float above the drop-down so changes can be previewed live.
        window.level = .aboveDropDown
        super.init(window: window)
        window.delegate = self
        buildUI()
        loadValues()

        // Keep the window in sync when settings change elsewhere (e.g. Restore Defaults).
        settingsObserver = NotificationCenter.default.addObserver(forName: Settings.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.loadValues() }
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func present() {
        loadValues()
        if let window, let screen = NSScreen.main {
            // Lower part of the screen, out of the drop-down's way.
            let visible = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: visible.midX - window.frame.width / 2,
                                          y: visible.minY + visible.height * 0.08))
        }
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        stopRecordingHotKey()
    }

    /// Clicking away (into a drop-down, say) stops recording, so keys typed there are never taken.
    func windowDidResignKey(_ notification: Notification) {
        stopRecordingHotKey()
    }

    // MARK: Layout

    private let contentWidth: CGFloat = 540

    private func buildUI() {
        configure(slider: opacitySlider, range: Settings.opacityRange.lowerBound * 100...Settings.opacityRange.upperBound * 100)
        configure(slider: heightSlider, range: Settings.heightRange)

        hotKeyButton.bezelStyle = .rounded
        hotKeyButton.target = self
        hotKeyButton.action = #selector(startRecordingHotKey)
        hotKeyButton.toolTip = "Click, then press the shortcut you want (must include \u{2318} or \u{2303}). Esc on its own cancels."
        hotKeyButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 170).isActive = true
        hotKeyResetButton.bezelStyle = .rounded
        hotKeyResetButton.target = self
        hotKeyResetButton.action = #selector(resetHotKey)

        textColorButton.bezelStyle = .rounded
        textColorButton.imagePosition = .imageLeading
        textColorButton.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textColorButton.target = self
        textColorButton.action = #selector(chooseTextColor)
        textColorButton.toolTip = "Choose the text color: color wheel, red / green / blue (0\u{2013}255) or hex."
        textColorButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 130).isActive = true
        textColorResetButton.bezelStyle = .rounded
        textColorResetButton.target = self
        textColorResetButton.action = #selector(resetTextColor)
        textColorResetButton.toolTip = "Back to Phosphor Green, #\(TextColor.phosphorGreen.hex)"
        restoreDefaultsButton.bezelStyle = .rounded
        restoreDefaultsButton.target = self
        restoreDefaultsButton.action = #selector(confirmRestoreDefaults)
        restoreDefaultsButton.toolTip = "Puts every setting above back to how Rabbit comes. Open at login stays as it is."
        hideFromSharingCheckbox.target = self
        hideFromSharingCheckbox.action = #selector(valueChanged)
        hideFromSharingCheckbox.toolTip = "Keeps what's in the terminal out of screen sharing, recordings and screenshots. Turn off to share or screenshot the terminal on purpose; it's back on the next time Rabbit starts."
        pulseTabsCheckbox.target = self
        pulseTabsCheckbox.action = #selector(valueChanged)
        pulseTabsCheckbox.toolTip = "A tab you're not looking at pulses until you open it."
        loginCheckbox.target = self
        loginCheckbox.action = #selector(loginItemChanged)
        loginCheckbox.toolTip = "Works best when Rabbit is in your Applications folder."

        let opacityRow = row(label: "Background opacity", controls: [opacitySlider, opacityValue])
        let heightRow = row(label: "Drop-down height", controls: [heightSlider, heightValue])
        let themeRow = row(label: "Text color", controls: [textColorButton, textColorResetButton])
        let hotKeyRow = row(label: "Show / hide shortcut", controls: [hotKeyButton, hotKeyResetButton])

        let shortcutsHeader = NSTextField(labelWithString: "Keyboard shortcuts")
        shortcutsHeader.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        let shortcuts = shortcutsGrid()

        let securityNote = note("Secure Keyboard Entry is always on. Pastes go straight in with control and invisible characters removed, and programs can\u{2019}t read or change your clipboard.",
                                color: .secondaryLabelColor)

        let header = headerView()
        let insets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        let stack = NSStackView(views: [header, opacityRow, heightRow, themeRow, hotKeyRow,
                                        pulseTabsCheckbox, hideFromSharingCheckbox, loginCheckbox, restoreDefaultsButton,
                                        shortcutsHeader, shortcuts, securityNote])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 9
        stack.setCustomSpacing(20, after: header)
        stack.setCustomSpacing(18, after: hotKeyRow)
        stack.setCustomSpacing(12, after: loginCheckbox)
        stack.setCustomSpacing(18, after: restoreDefaultsButton)
        stack.setCustomSpacing(6, after: shortcutsHeader)
        stack.setCustomSpacing(18, after: shortcuts)
        stack.edgeInsets = insets
        stack.translatesAutoresizingMaskIntoConstraints = false

        // Notes wrap inside the window's margins instead of running past the edge.
        securityNote.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor,
                                            constant: -(insets.left + insets.right)).isActive = true

        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: contentWidth),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        window?.contentView = content
        // Size the window to fit everything, including the shortcuts list.
        window?.setContentSize(content.fittingSize)
    }

    /// Two columns: the keys, then what they do. The first row shows the current hotkey.
    private func shortcutsGrid() -> NSGridView {
        let shortcuts: [(keys: String, action: String)] = [
            (Settings.hotKey.display, "Show or hide Rabbit on the display under the mouse"),
            ("\u{2318}1 \u{2013} \u{2318}4", "Tabs 1\u{2013}4 of the selected window"),
            ("\u{2318}W", "Open a second window, or close the selected one"),
            ("\u{2318}S", "Switch to the other window"),
            ("\u{2318}E", "Clear scrollback"),
            ("\u{2318}F", "Find (Return for the next match, \u{21E7}Return for the previous)"),
        ]
        var firstKeysLabel: NSTextField?
        let rows: [[NSView]] = shortcuts.map { shortcut in
            let keys = NSTextField(labelWithString: shortcut.keys)
            keys.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
            if firstKeysLabel == nil { firstKeysLabel = keys }
            let action = NSTextField(labelWithString: shortcut.action)
            action.textColor = .secondaryLabelColor
            return [keys, action]
        }
        hotKeyShortcutLabel = firstKeysLabel
        let grid = NSGridView(views: rows)
        grid.rowSpacing = 5
        grid.columnSpacing = 18
        grid.column(at: 0).xPlacement = .leading
        return grid
    }

    /// The app icon, name and version across the top, the way macOS apps usually show them.
    private func headerView() -> NSStackView {
        let icon = NSImageView(image: NSImage(named: "AppIcon") ?? NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true

        let name = NSTextField(labelWithString: "Rabbit")
        name.font = .systemFont(ofSize: 20, weight: .semibold)
        let version = NSTextField(labelWithString: AppVersion.display)
        version.textColor = .secondaryLabelColor
        version.toolTip = AppVersion.revision

        let text = NSStackView(views: [name, version])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2

        let header = NSStackView(views: [icon, text])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 14
        return header
    }

    /// A secondary-text label that wraps onto more lines instead of overflowing.
    private func note(_ text: String, color: NSColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.textColor = color
        label.isSelectable = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    private func configure(slider: NSSlider, range: ClosedRange<Double>) {
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(valueChanged)
        slider.widthAnchor.constraint(equalToConstant: 260).isActive = true
    }

    private func row(label: String, controls: [NSView]) -> NSStackView {
        let title = NSTextField(labelWithString: label)
        title.widthAnchor.constraint(equalToConstant: 150).isActive = true
        for case let field as NSTextField in controls where field.widthAnchor.constraintsAffectingLayout.isEmpty {
            field.widthAnchor.constraint(equalToConstant: 50).isActive = true
            field.alignment = .right
        }
        let row = NSStackView(views: [title] + controls)
        row.orientation = .horizontal
        row.spacing = 8
        return row
    }

    // MARK: Values

    private func loadValues() {
        opacitySlider.doubleValue = Settings.opacity * 100
        heightSlider.doubleValue = Settings.heightPercent
        let textColor = Settings.textColor
        textColorButton.title = "#" + textColor.hex
        textColorButton.image = Self.swatch(textColor)
        textColorResetButton.isEnabled = textColor != .phosphorGreen
        hideFromSharingCheckbox.state = Settings.hideFromScreenSharing ? .on : .off
        pulseTabsCheckbox.state = Settings.pulseTabs ? .on : .off
        loginCheckbox.state = SMAppService.mainApp.status == .enabled ? .on : .off
        if recorderMonitor == nil {
            hotKeyButton.title = Settings.hotKey.display
        }
        hotKeyResetButton.isEnabled = Settings.hotKey != Settings.defaultHotKey
        hotKeyShortcutLabel?.stringValue = Settings.hotKey.display
        updateLabels()
    }

    private func updateLabels() {
        opacityValue.stringValue = "\(Int(opacitySlider.doubleValue.rounded()))%"
        heightValue.stringValue = "\(Int(heightSlider.doubleValue.rounded()))%"
    }

    @objc private func valueChanged() {
        Settings.opacity = opacitySlider.doubleValue / 100
        Settings.heightPercent = heightSlider.doubleValue.rounded()
        Settings.hideFromScreenSharing = hideFromSharingCheckbox.state == .on
        Settings.pulseTabs = pulseTabsCheckbox.state == .on
        updateLabels()
        Settings.notifyChanged()
    }

    // MARK: Text color

    @objc private func chooseTextColor() {
        guard let window, colorPicker == nil else { return }
        stopRecordingHotKey()
        let picker = ColorPickerSheet(color: Settings.textColor) { color in
            Settings.textColor = color          // shows in the terminal as you pick
            Settings.notifyChanged()
        }
        colorPicker = picker
        picker.begin(on: window) { [weak self] _ in
            self?.colorPicker = nil
            self?.loadValues()
        }
    }

    @objc private func resetTextColor() {
        Settings.textColor = .phosphorGreen
        Settings.notifyChanged()
        loadValues()
    }

    /// A small rounded square of `color` for the text color button.
    private static func swatch(_ color: TextColor) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
            color.nsColor.setFill()
            path.fill()
            NSColor.black.withAlphaComponent(0.35).setStroke()
            path.stroke()
            return true
        }
    }

    // MARK: Restore defaults

    /// Asks first (as a sheet on this window), since it throws away every setting you've chosen.
    @objc private func confirmRestoreDefaults() {
        guard let window else { return }
        stopRecordingHotKey()
        let alert = NSAlert()
        alert.messageText = "Restore the default settings?"
        alert.informativeText = "Opacity, height, text color and the show / hide shortcut go back to how Rabbit comes. Open at login stays as it is."
        alert.addButton(withTitle: "Restore Defaults")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            MainActor.assumeIsolated {
                Settings.restoreDefaults()
                Settings.notifyChanged()
                self?.loadValues()
            }
        }
    }

    // MARK: Launch at login

    /// Uses Apple's built-in login item service: no helper app or background agent is installed.
    @objc private func loginItemChanged() {
        let service = SMAppService.mainApp
        do {
            if loginCheckbox.state == .on {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn\u{2019}t change the login setting"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        if service.status == .requiresApproval {
            let alert = NSAlert()
            alert.messageText = "Approve Rabbit in System Settings"
            alert.informativeText = "macOS needs you to allow Rabbit under General \u{203A} Login Items before it can open at login."
            alert.addButton(withTitle: "Open Login Items")
            alert.addButton(withTitle: "Later")
            if alert.runModal() == .alertFirstButtonReturn {
                SMAppService.openSystemSettingsLoginItems()
            }
        }
        loadValues()
    }

    // MARK: Hotkey recorder

    @objc private func startRecordingHotKey() {
        guard recorderMonitor == nil else { return }
        hotKeyButton.title = "Press a shortcut\u{2026}"
        // A local monitor only sees keys typed into Rabbit's own windows, and only while recording.
        recorderMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let handled = MainActor.assumeIsolated { () -> Bool in
                // Only keys typed into Preferences itself: typing in a drop-down goes on as usual.
                guard let self, let window = self.window, event.window === window else { return false }
                self.recorded(event)
                return true
            }
            return handled ? nil : event
        }
    }

    private func stopRecordingHotKey() {
        if let monitor = recorderMonitor {
            NSEvent.removeMonitor(monitor)
            recorderMonitor = nil
        }
        hotKeyButton.title = Settings.hotKey.display
    }

    private func recorded(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        // Esc on its own cancels; with ⌃, ⌥ or ⌘ it's a shortcut like any other (e.g. ⌘⎋).
        if Int(event.keyCode) == kVK_Escape, flags.isDisjoint(with: [.control, .option, .command]) {
            stopRecordingHotKey()
            return
        }
        var modifiers = 0
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        if flags.contains(.command) { modifiers |= cmdKey }

        let combo = HotKeyCombo(keyCode: Int(event.keyCode), modifiers: modifiers)
        guard combo.isValid else {
            NSSound.beep()
            hotKeyButton.title = "Use \u{2318} or \u{2303} with a key\u{2026}"
            return
        }
        stopRecordingHotKey()
        Settings.hotKey = combo
        Settings.notifyChanged()
        loadValues()
    }

    @objc private func resetHotKey() {
        stopRecordingHotKey()
        Settings.hotKey = Settings.defaultHotKey
        Settings.notifyChanged()
        loadValues()
    }
}
