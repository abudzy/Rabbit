import AppKit
import os
import SwiftTerm

/// Sits between SwiftTerm's TerminalView and LocalProcessTerminalView so Rabbit can
/// decide what programs running in the terminal are allowed to do. Everything is
/// forwarded unchanged except the clipboard escape sequences (OSC 52), which are
/// always refused: a program (or a remote host over ssh) can neither read nor
/// overwrite your clipboard. Use normal selection and ⌘C / ⌘V instead.
/// A click opens web links (http / https) only, after SwiftTerm's own link checks. Local
/// files, file: URLs and other schemes are refused: a program or remote host chooses what it
/// prints, so a click should never open a document, app, disk image or custom URL handler.
@MainActor
final class TerminalPolicy: TerminalViewDelegate {
    weak var target: LocalProcessTerminalView?
    /// Called after the terminal resizes, scrolls or redraws lines (moves the splash's glow).
    var onDisplayChange: (() -> Void)?
    /// Called when a program rings the bell (so a tab you're not looking at can pulse).
    var onBell: (() -> Void)?

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        target?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
        onDisplayChange?()
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        target?.setTerminalTitle(source: source, title: title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        target?.hostCurrentDirectoryUpdate(source: source, directory: directory)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        target?.send(source: source, data: data)
    }

    func scrolled(source: TerminalView, position: Double) {
        target?.scrolled(source: source, position: position)
        onDisplayChange?()
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        target?.rangeChanged(source: source, startY: startY, endY: endY)
        onDisplayChange?()
    }

    func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
        guard Self.isWebLink(request.link) else {
            NSSound.beep()
            return
        }
        target?.requestOpenLink(source: source, request: request)
    }

    /// True for an http or https URL with a host, and nothing else. Printable ASCII only: a link
    /// with invisible, direction-changing or look-alike characters just beeps, so it never
    /// reaches SwiftTerm's "Link blocked" alert, which shows the link in a window that screen
    /// sharing can see.
    nonisolated static func isWebLink(_ link: String) -> Bool {
        guard !link.isEmpty, link.utf8.count <= 2048,
              link.unicodeScalars.allSatisfy({ (0x21...0x7E).contains($0.value) }),
              let url = URL(string: link),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty else { return false }
        return true
    }

    /// The bell (BEL from a program): a quick flash of the pane, never a sound.
    func bell(source: TerminalView, style: BellStyle) {
        (source as? RabbitTerminalView)?.flashBell()
        onBell?()
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        // Refused: programs may not write the clipboard.
    }

    func clipboardRead(source: TerminalView) -> Data? {
        nil
    }

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        target?.programStatusChanged(source: source, records: records)
    }

    func selectionFinished(source: TerminalView) {
        target?.selectionFinished(source: source)
    }
}

/// One tab: a terminal view and its shell process.
@MainActor
final class TerminalSession: NSObject, LocalProcessTerminalViewDelegate {
    let view: RabbitTerminalView
    private let policy = TerminalPolicy()
    private var started = false
    private var closing = false

    /// Called when the shell ends by itself (the user typed `exit`, or it crashed).
    /// Not called when Rabbit closes the session.
    var onShellExit: ((TerminalSession) -> Void)?

    /// Called on the main thread when the shell or a program prints something or rings the bell,
    /// at most once per run-loop pass however much arrives. The shell's first second and a half
    /// (its startup and first prompt) doesn't count.
    var onActivity: (() -> Void)?
    private var shellStarted = Date.distantFuture

    /// SwiftTerm features Rabbit doesn't need are switched off, so their parsers
    /// can't be reached by whatever a program (or a remote host) prints.
    /// Features SwiftTerm has no setting for (inline images, sixel, color changes,
    /// clipboard sequences) are removed in the patched SwiftTerm, abudzy/SwiftTerm-Rabbit.
    private static func hardenedOptions() -> TerminalOptions {
        TerminalOptions(
            cursorStyle: .blinkBlock,                         // a program may still pick its own
            scrollback: 2000,
            enableSixelReported: false,                       // don't advertise image support
            kittyGraphics: KittyGraphicsConfiguration(storageLimitBytesPerScreen: 0), // Kitty images off
            featureReport: nil,                               // no iTerm2 capability report
            maximumOscBytes: 64 * 1024,                       // cap escape payloads (default is 65 MB)
            kittyClipboardPolicy: [],                         // Kitty clipboard protocol off
            enableOsc8Hyperlinks: false,                      // no disguised links; plain URLs still work
            enableRectangularAreaChecksum: false              // no screen read-back (DECRQCRA)
        )
    }

    /// What applySettings last applied, so a settings change only touches what changed.
    private var appliedThemeID = Settings.theme.id

    override init() {
        view = RabbitTerminalView(frame: NSRect(x: 0, y: 0, width: 900, height: 400),
                                  font: Theme.font,
                                  options: Self.hardenedOptions())
        super.init()
        view.autoresizingMask = [.width, .height]
        policy.target = view
        view.terminalDelegate = policy   // weak reference; `policy` is kept alive by this session
        view.processDelegate = self
        Theme.apply(to: view, opacity: Settings.opacity)
        view.optionAsMetaKey = true      // ⌥B / ⌥F / ⌥⌫ work on words in the shell
        // Text is always drawn in the order it was printed: no right-to-left reordering, which
        // output could use to make text look different from what it is (and which keeps SwiftTerm's
        // bidi code out of reach). Programs can't switch it back.
        view.bidiHostPolicy = .legacyLeftToRight
        // Clicks are never turned into input for the program by shell-prompt markers (OSC 133).
        view.semanticPromptClickBehavior = .disabled
        // A plain click opens a web link (no ⌘ needed), and a link under the pointer is
        // underlined so it's clear it will open. Only http/https links open (TerminalPolicy).
        view.linkHighlightMode = .hover
        // Programs get mouse input only while this drop-down has the focus (DropDownManager).
        view.allowMouseReporting = false
        // A selection is dropped when a program rewrites the text under it, so ⌘C copies what
        // you selected or nothing.
        view.notifyUpdateChanges = true
        view.clearsSelectionWhenTextChanges = true

        policy.onBell = { [weak self] in self?.activity() }
        // Output batches are announced on SwiftTerm's I/O thread; one hop to the main thread
        // covers everything that arrives before it runs.
        let queued = OSAllocatedUnfairLock(initialState: false)
        let owner = WeakSession(self)
        view.setProcessOutputHandler {
            let first = queued.withLock { pending -> Bool in
                defer { pending = true }
                return !pending
            }
            guard first else { return }
            DispatchQueue.main.async {
                queued.withLock { $0 = false }
                MainActor.assumeIsolated { owner.session?.activity() }
            }
        }
    }

    private func activity() {
        guard Date().timeIntervalSince(shellStarted) > 1.5 else { return }
        onActivity?()
    }

    /// False for the panes you're not working in, so their text is faded (Settings.inactivePaneText).
    var isSelectedPane = true {
        didSet {
            if isSelectedPane != oldValue {
                Theme.applyTextColor(to: view, selected: isSelectedPane)
                placeSplash()
            }
        }
    }

    func start() {
        guard !started else { return }
        started = true
        let cell = view.cellSizeInPoints
        let aspect = cell.width > 0 ? Double(cell.height / cell.width) : 2
        if let plan = Splash.take(columns: columnsShown, rows: view.terminalDimensions.rows, cellAspect: aspect) {
            let anchor = view.anchorAtCursor()
            view.feed(text: plan.text)
            // Its lines are cut, not re-wrapped into a jumble, when the pane gets narrower
            // (⌘W), and show whole again when it's wide enough.
            view.keepWidthOfLinesAboveCursor()
            let glow = SplashGlow(plan: plan, font: view.font)
            view.addSubview(glow)
            splash = (glow, anchor + 1, plan.canvas.plainLines)
            policy.onDisplayChange = { [weak self] in self?.placeSplash() }
            placeSplash()
        }
        startShell()
    }

    /// The splash's glow, the line the splash starts on, and the text of its lines.
    private var splash: (glow: SplashGlow, firstLine: Int, lines: [String])?

    /// Keeps the glow over the splash lines; removes it for good once any of them was cleared,
    /// rewritten or trimmed. Hidden while they're scrolled out of view or a full-screen program
    /// is up.
    private func placeSplash() {
        guard let (glow, firstLine, lines) = splash else { return }
        let intact = lines.indices.allSatisfy { view.textOfLine(anchor: firstLine + $0) == lines[$0] }
        guard intact else {
            glow.removeFromSuperview()
            splash = nil
            policy.onDisplayChange = nil
            return
        }
        let cell = view.cellSizeInPoints
        guard let row = view.visibleRow(ofAnchor: firstLine), cell.height > 0,
              row + lines.count > 0, row < view.terminalDimensions.rows else {
            glow.isHidden = true
            return
        }
        glow.alphaValue = isSelectedPane ? 1 : CGFloat(Settings.inactivePaneText) / 100
        glow.place(origin: CGPoint(x: 0, y: CGFloat(row) * cell.height), cell: cell)
    }

    /// How many columns fit in this pane right now (as Panes measures them).
    private var columnsShown: Int {
        let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        return Int(view.bounds.width / PanesController.cellWidth(of: view.font, scale: scale))
    }

    func applySettings() {
        view.backgroundOpacity = CGFloat(Settings.opacity)
        let font = Theme.font
        if view.font.fontName != font.fontName || view.font.pointSize != font.pointSize {
            view.font = font
        }
        if Settings.theme.id != appliedThemeID {
            appliedThemeID = Settings.theme.id
            Theme.applyTextColor(to: view, selected: isSelectedPane)
        }
    }

    /// ⌘E: wipes the scrollback history from memory. At a shell prompt the visible screen is
    /// cleared too (the shell redraws its prompt); while a program is running only the
    /// scrollback is wiped, so the program's own display isn't disturbed.
    func clearScrollback() {
        view.clearScrollback()
        view.findText = nil        // what you searched for goes too
        guard !hasRunningJob, view.process?.running == true else { return }
        view.send(txt: "\u{0C}")   // Ctrl-L: the shell clears the screen and redraws its prompt
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.view.clearScrollback()   // in case the old screen was pushed into history
        }
    }

    /// The terminal's foreground process group, read through a fresh duplicate of the terminal's
    /// descriptor (a saved descriptor number could already belong to something else after exit).
    private func foregroundGroup() -> pid_t? {
        guard let process = view.process, process.running,
              case .success(let duplicate) = process.duplicatePrimaryDescriptor(), let fd = duplicate else { return nil }
        defer { Darwin.close(fd) }
        let group = tcgetpgrp(fd)
        return group > 0 ? group : nil
    }

    /// True when something other than the shell itself is in the foreground
    /// (ssh, vim, a long-running command), so closing the tab would kill it.
    var hasRunningJob: Bool {
        guard let shellPid = view.process?.shellPid, shellPid > 0, let group = foregroundGroup() else { return false }
        return group != shellPid
    }

    /// Ends the shell and everything it started.
    ///
    /// Interactive shells ignore SIGTERM (what SwiftTerm's terminate() sends), so the shell
    /// gets SIGHUP, the "terminal hung up" signal that shells exit on and pass on to their
    /// jobs, the same as closing a Terminal.app window. If it's still alive after 2 seconds
    /// it is force-killed, so a closed tab never leaves a shell running in the background.
    func close() {
        guard !closing else { return }
        closing = true

        guard let process = view.process, process.running else { return }
        // Signals go through SwiftTerm's reaper, which never signals a process ID after the
        // shell has been reaped (it could belong to something else by then).
        process.signal(SIGHUP)
        view.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if process.running { process.signal(SIGKILL) }
        }
    }

    /// The shell's process ID while it runs (for the quit sequence; 0 when none).
    var shellPid: pid_t {
        guard let process = view.process, process.running else { return 0 }
        return process.shellPid
    }

    /// The foreground job's process group, if a program other than the shell is in front.
    var foregroundJobGroup: pid_t? {
        guard let shellPid = view.process?.shellPid, shellPid > 0,
              let group = foregroundGroup(), group != shellPid else { return nil }
        return group
    }

    /// Quitting: force-kills the shell (through the reaper) if it's still running.
    func forceKill() {
        view.process?.signal(SIGKILL)
    }

    // MARK: Shell

    private func startShell() {
        guard !closing else { return }
        let shell = Security.loginShell()
        let shellName = (shell as NSString).lastPathComponent
        shellStarted = Date()
        view.startProcess(
            executable: shell,
            args: [],
            environment: Security.childEnvironment(shell: shell),
            execName: "-" + shellName,          // leading "-" = login shell, like Terminal.app
            currentDirectory: Security.homeDirectory()
        )
    }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        guard !closing else { return }
        onShellExit?(self)
    }

    func processFailedToStart(source: TerminalView, error: LocalProcessError) {}
}

/// Lets the output handler (which runs off the main thread) reach its session without keeping it alive.
private final class WeakSession: @unchecked Sendable {
    weak var session: TerminalSession?
    init(_ session: TerminalSession) { self.session = session }
}
