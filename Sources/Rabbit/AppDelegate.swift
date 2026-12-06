import AppKit
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var dropDowns: DropDownManager!
    private var statusItem: NSStatusItem!
    private var hotKeyUnavailableItem: NSMenuItem!
    private var hotKey: HotKey?
    private var registeredHotKey: HotKeyCombo?
    private var unavailableHotKey: HotKeyCombo?   // last combo another app owned; don't retry it on every settings change
    private var preferences: PreferencesWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.registerDefaults()
        PastedImage.removeAll()                         // left over if Rabbit didn't quit normally
        NSWindow.allowsAutomaticWindowTabbing = false   // no window tabs, no Show Tab Bar menu items
        let atLogin = Self.launchedAtLogin()

        dropDowns = DropDownManager()

        buildMainMenu()
        buildStatusItem()

        // The hotkey (default Command + Escape) toggles the drop-down on the display under the mouse.
        // At login the warning waits in the menu bar menu instead: a dialog would take the
        // keyboard from whatever you're typing into as you log in.
        if !registerHotKey(Settings.hotKey), !atLogin {
            showHotKeyWarning(Settings.hotKey)
        }

        NotificationCenter.default.addObserver(forName: Settings.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.dropDowns.applySettings()
                self?.hotKeySettingChanged()
            }
        }

        // Opened by hand, Rabbit drops down at once. Opened at login it waits in the menu bar for
        // the shortcut: dropping down then would take the keyboard from whatever you're starting
        // to type in (a password manager unlock, say) and send those keys to a shell instead.
        if !atLogin {
            dropDowns.toggleOnMouseDisplay()
        }
    }

    /// How soon after you log in a launch still counts as the login item opening Rabbit.
    static let loginLaunchWindow: TimeInterval = 180

    /// True when Rabbit is a login item and this launch came within `loginLaunchWindow` of your
    /// login. macOS doesn't tell an app that the login item service opened it, so this is a
    /// best guess from your login time in the system's login records; the only cost of a wrong
    /// guess is that the drop-down waits for the shortcut.
    static func launchedAtLogin() -> Bool {
        guard SMAppService.mainApp.status == .enabled, let login = consoleLoginTime() else { return false }
        let sinceLogin = Date().timeIntervalSince(login)
        return sinceLogin >= 0 && sinceLogin < loginLaunchWindow
    }

    /// When you last logged in at this Mac's screen, from the login records (utmpx).
    private static func consoleLoginTime() -> Date? {
        let user = NSUserName()
        var latest: Date?
        setutxent()
        defer { endutxent() }
        while let entry = getutxent() {
            let record = entry.pointee
            guard record.ut_type == USER_PROCESS,
                  field(record.ut_line) == "console",
                  field(record.ut_user) == user else { continue }
            let time = Date(timeIntervalSince1970: TimeInterval(record.ut_tv.tv_sec))
            if latest.map({ time > $0 }) ?? true { latest = time }
        }
        return latest
    }

    /// A fixed-size C character field as a string (it isn't always NUL-terminated).
    private static func field<T>(_ value: T) -> String {
        withUnsafeBytes(of: value) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Quitting ends every shell, so ask first while a program is still running in one
    /// (the same rule as closing a window with ⌘W).
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let running = dropDowns.runningJobCount
        guard running > 0 else { return .terminateNow }
        return ConfirmWarning(quittingWith: running).run() ? .terminateNow : .terminateCancel
    }

    /// Every shell gets SIGHUP (and its foreground job, which may be in another process group);
    /// whatever is still running half a second later is force-killed, so nothing keeps running
    /// after Rabbit quits, even a program that ignores the hang-up.
    func applicationWillTerminate(_ notification: Notification) {
        let sessions = dropDowns.allSessions
        let shells = sessions.map(\.shellPid).filter { $0 > 0 }
        let jobs = sessions.compactMap(\.foregroundJobGroup)
        dropDowns.shutdown()
        jobs.forEach { killpg($0, SIGHUP) }
        if !shells.isEmpty {
            // SwiftTerm's reaper threads reap the shells as they exit; stop waiting once all have.
            for _ in 0..<10 where shells.contains(where: { kill($0, 0) == 0 }) {
                usleep(50_000)
            }
            sessions.forEach { $0.forceKill() }
            jobs.forEach { killpg($0, SIGKILL) }
        }
        Security.setSecureKeyboardEntry(false)
        PastedImage.removeAll()
    }

    /// Clicking Rabbit's Dock icon while it runs shows or hides the drop-down on the display
    /// under the mouse, just like the hotkey.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        dropDowns.toggleOnMouseDisplay()
        return false
    }

    // Window restoration ("Resume") is off: nothing about Rabbit's windows or their
    // contents is written to ~/Library/Saved Application State.
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func application(_ app: NSApplication, shouldSaveSecureApplicationState coder: NSCoder) -> Bool { false }

    // MARK: Hotkey

    /// Registers `combo` as the show/hide hotkey, replacing the current one.
    private func registerHotKey(_ combo: HotKeyCombo) -> Bool {
        hotKey = nil   // unregister the old combination first
        hotKey = HotKey(keyCode: combo.keyCode, modifiers: combo.modifiers) { [weak self] in
            self?.dropDowns.toggleOnMouseDisplay()
        }
        registeredHotKey = hotKey == nil ? nil : combo
        unavailableHotKey = hotKey == nil ? combo : nil
        return hotKey != nil
    }

    /// When the hotkey is changed in Preferences, switch to it. If another app already owns
    /// that combination, keep the previous hotkey and say so.
    private func hotKeySettingChanged() {
        let wanted = Settings.hotKey
        guard wanted != registeredHotKey, wanted != unavailableHotKey else { return }
        let previous = registeredHotKey
        if registerHotKey(wanted) { return }

        showHotKeyWarning(wanted)
        if let previous, registerHotKey(previous) {
            Settings.hotKey = previous
            Settings.notifyChanged()
        }
    }

    // MARK: Actions

    @objc func toggleDropDown() {
        dropDowns.toggleOnMouseDisplay()
    }

    @objc func clearScrollback() {
        dropDowns.focused?.panes.clearActiveScrollback()
    }

    /// The standard macOS About panel: icon, name and version. The build number is left out
    /// (an empty `.version` stops the panel adding it in parentheses).
    @objc func showAbout() {
        let credits = NSAttributedString(
            string: "A drop-down terminal for macOS.",
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                         .foregroundColor: NSColor.secondaryLabelColor])
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits, .version: ""])
        // Keep the About window above the drop-down (it would open behind it otherwise).
        for window in NSApp.windows where window.isVisible && !(window is DropDownPanel) && window.level < .aboveDropDown {
            window.level = .aboveDropDown
        }
    }

    @objc func openPreferences() {
        if preferences == nil {
            preferences = PreferencesWindowController()
        }
        preferences?.present()
    }

    // Tab and window shortcuts act on whichever drop-down has focus. Tabs can't be closed.
    // (Inside the code a drop-down's terminal windows are called panes.)

    /// ⌘W: in a drop-down, a new terminal window, or once split, closes the selected one.
    /// In Rabbit's other windows (Preferences, About) it closes that window.
    @objc func toggleWindow() {
        if let dropDown = dropDowns.focused {
            dropDown.panes.split()
        } else if let window = NSApp.keyWindow, !(window is DropDownPanel) {
            window.performClose(nil)
        }
    }

    /// ⌘W reads "Close Window" once the drop-down is split.
    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleWindow) {
            let closes = dropDowns.focused.map { $0.panes.isSplit } ?? true
            item.title = closes ? "Close Window" : "New Window"
        }
        return true
    }

    @objc func switchPane() {
        dropDowns.focused?.panes.switchPane()
    }

    @objc func nextTab() {
        dropDowns.focused?.panes.nextTab()
    }

    @objc func selectTab(_ sender: NSMenuItem) {
        dropDowns.focused?.panes.selectTab(sender.tag)
    }

    // MARK: Menus

    /// The menu bar while Rabbit is in front; it's also what makes ⌘C, ⌘V, ⌘A, ⌘Q and the
    /// tab and window shortcuts work inside the terminal.
    private func buildMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Rabbit", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Preferences\u{2026}", action: #selector(openPreferences), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Rabbit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        let clear = editMenu.addItem(withTitle: "Clear Scrollback", action: #selector(clearScrollback), keyEquivalent: "e")
        clear.target = self
        editMenu.addItem(.separator())
        // Find goes to the focused terminal through the responder chain (SwiftTerm's find bar,
        // where Return finds the next match and ⇧Return the previous one).
        let find = NSMenuItem(title: "Find\u{2026}", action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: "f")
        find.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        editMenu.addItem(find)
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        let tabItem = NSMenuItem()
        let tabMenu = NSMenu(title: "Tab")
        tabMenu.addItem(withTitle: "New Window", action: #selector(toggleWindow), keyEquivalent: "w")  // once split, closes the selected window; never a tab
        tabMenu.addItem(.separator())
        // Every shortcut is ⌘ and one key, all within reach of the left hand.
        tabMenu.addItem(withTitle: "Switch Window", action: #selector(switchPane), keyEquivalent: "s")
        tabMenu.addItem(.separator())
        // ⌘`: the selected window's next tab, round and round.
        tabMenu.addItem(withTitle: "Next Tab", action: #selector(nextTab), keyEquivalent: "`")
        // ⌘1–⌘4: a tab of the selected window, directly.
        for number in 1...TerminalPane.maxTabs {
            let item = NSMenuItem(title: "Tab \(number)", action: #selector(selectTab(_:)), keyEquivalent: "\(number)")
            item.tag = number - 1
            tabMenu.addItem(item)
        }
        for item in tabMenu.items {
            item.target = self
        }
        tabItem.submenu = tabMenu
        mainMenu.addItem(tabItem)

        NSApp.mainMenu = mainMenu
    }

    /// The Rabbit logo for the menu bar: a vector template image (macOS tints it white or black
    /// to match the menu bar). A plain `swift run` has no app bundle, so it falls back to a
    /// system symbol there.
    private static func menuBarImage() -> NSImage? {
        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf"),
           let image = NSImage(contentsOf: url) {
            image.isTemplate = true
            image.accessibilityDescription = "Rabbit"
            return image
        }
        let fallback = NSImage(systemSymbolName: "hare.fill", accessibilityDescription: "Rabbit")
        fallback?.isTemplate = true
        return fallback
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = Self.menuBarImage()
            button.imagePosition = .imageOnly
        }

        let menu = NSMenu()
        menu.delegate = self
        let versionItem = NSMenuItem(title: AppVersion.display, action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(withTitle: "About Rabbit", action: #selector(showAbout), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Show / Hide Rabbit on This Display", action: #selector(toggleDropDown), keyEquivalent: "")
        menu.addItem(withTitle: "Preferences\u{2026}", action: #selector(openPreferences), keyEquivalent: "")
        hotKeyUnavailableItem = NSMenuItem(title: "", action: #selector(openPreferences), keyEquivalent: "")
        hotKeyUnavailableItem.isHidden = true
        menu.addItem(hotKeyUnavailableItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Rabbit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) {
            item.target = self
        }
        statusItem.menu = menu
    }

    /// Shows the "shortcut is taken" item, when it is, each time the menu bar menu opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        hotKeyUnavailableItem.isHidden = hotKey != nil
        hotKeyUnavailableItem.title = "\(Settings.hotKey.display) Is Used by Another App \u{2014} Choose a Shortcut\u{2026}"
    }

    private func showHotKeyWarning(_ combo: HotKeyCombo) {
        let alert = NSAlert()
        alert.messageText = "Rabbit couldn\u{2019}t use \(combo.display) as its shortcut"
        alert.informativeText = "Another app (iTerm2\u{2019}s hotkey window, for example) is already using it. Choose a different shortcut in Rabbit\u{2019}s Preferences. You can always open Rabbit from the rabbit icon in the menu bar."
        alert.runModal()
    }
}
