import AppKit

/// One pane: its tab strip across the full width at the top, and below it whichever of its
/// tabs is selected.
final class PaneView: NSView {
    static let stripHeight: CGFloat = 5

    let tabStrip = TabStrip()
    private(set) var terminal: NSView?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        tabStrip.wantsLayer = true
        addSubview(tabStrip)
        applyBackground()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(terminal newTerminal: NSView) {
        if terminal !== newTerminal {
            terminal?.removeFromSuperview()
            terminal = newTerminal
            addSubview(newTerminal)
        }
        layoutChildren()
    }

    /// The strip matches the terminals' background opacity, so it reads as part of the pane.
    func applyBackground() {
        tabStrip.layer?.backgroundColor = Theme.background.withAlphaComponent(Settings.opacity).cgColor
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        layoutChildren()
    }

    override func layout() {
        super.layout()
        layoutChildren()
    }

    private func layoutChildren() {
        let height = Self.stripHeight
        tabStrip.frame = NSRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
        terminal?.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - height))
    }
}

/// One pane and its tabs: always exactly `maxTabs` shells, cycled with ⌘` or picked with ⌘1–⌘4 while the pane is
/// selected. Tabs can't be closed: a shell that exits (`exit`, ⌃D) is replaced by a fresh one in
/// the same tab. The tab you're on is a row of small backtick-like ticks in the first quarter of the
/// pane's top edge, sparser for each later tab (tab 1 densest, tab 4 sparsest). When a tab you're not looking at prints
/// something or rings the bell, the ticks pulse until you open it (Settings.pulseTabs).
///
/// Tabs have no names at all. Programs can ask a terminal to set its title, and a
/// malicious program or remote host could use that to make a tab look like something
/// it isn't (e.g. an ssh session labelled as local), so Rabbit never shows program titles.
@MainActor
final class TerminalPane {
    static let maxTabs = 4

    let view = PaneView(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
    private var sessions: [TerminalSession] = []
    private var activeIndex = 0
    /// Which tabs have new output or rang the bell since you last looked at them.
    private var pulsing: [Bool] = []

    /// Called when a click in the terminal selects this pane.
    var onActivate: ((TerminalPane) -> Void)?
    /// Called when the pane's tabs were all closed (⌘W), so the pane itself can be removed.
    var onEmpty: ((TerminalPane) -> Void)?

    /// Whether this is the pane you're working in (and its drop-down has the focus): its text
    /// and tabs are in the full text color, every other pane's are faded.
    var isSelected = true {
        didSet {
            if isSelected != oldValue {
                markSessions()
                refreshTabBar()
            }
        }
    }

    /// Whether programs here get mouse input (only in the focused drop-down).
    var mouseReporting = false {
        didSet {
            if mouseReporting != oldValue { sessions.forEach { $0.view.allowMouseReporting = mouseReporting } }
        }
    }

    var tabCount: Int { sessions.count }

    /// Every tab's session (for the quit sequence).
    var allSessions: [TerminalSession] { sessions }

    /// How many tabs here have something other than the shell in the foreground.
    var runningJobCount: Int { sessions.filter(\.hasRunningJob).count }

    /// The selected tab.
    var activeSession: TerminalSession? {
        sessions.indices.contains(activeIndex) ? sessions[activeIndex] : nil
    }

    /// The font size of this pane's terminals (for working out how many panes fit).
    var font: NSFont? { sessions.first?.view.font }

    // MARK: Tabs

    /// Adds a tab at the end, shows it, and starts its shell.
    private func newTab() {
        let session = makeSession()
        sessions.append(session)
        pulsing.append(false)
        select(sessions.count - 1)   // on screen first, so the shell starts at the pane's real size
        session.start()
    }

    /// A new pane opens with all its tabs, then shows the first one.
    func openAllTabs() {
        while sessions.count < Self.maxTabs { newTab() }
        select(0)
    }

    private func makeSession() -> TerminalSession {
        let session = TerminalSession()
        let started = Date()
        session.onShellExit = { [weak self] exited in
            // A shell that dies right away (a broken login shell, say) is retried after a pause,
            // not in a tight loop.
            let delay = Date().timeIntervalSince(started) < 2 ? 2.0 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                MainActor.assumeIsolated { self?.restart(exited) }
            }
        }
        session.view.onMouseDown = { [weak self] in
            guard let self else { return }
            self.onActivate?(self)
        }
        session.view.allowMouseReporting = mouseReporting
        session.onActivity = { [weak self, weak session] in
            guard let self, let session else { return }
            self.activity(in: session)
        }
        return session
    }

    /// A tab whose shell exited gets a fresh shell in the same place.
    private func restart(_ exited: TerminalSession) {
        guard let index = sessions.firstIndex(where: { $0 === exited }) else { return }
        exited.view.removeFromSuperview()
        let session = makeSession()
        sessions[index] = session
        pulsing[index] = false
        if index == activeIndex {
            select(index)
        } else {
            refreshTabBar()
        }
        session.start()
    }

    /// ⌘`: the next tab, wrapping from the last back to the first.
    func selectNext() {
        guard !sessions.isEmpty else { return }
        select((activeIndex + 1) % sessions.count)
    }

    func select(_ index: Int) {
        guard sessions.indices.contains(index) else { return }
        let hadFocus = hasKeyboardFocus
        activeIndex = index
        if pulsing.indices.contains(index) { pulsing[index] = false }
        view.show(terminal: sessions[index].view)
        markSessions()
        refreshTabBar()
        if hadFocus || isSelected { focusActive() }
    }

    /// Gives the selected tab keyboard focus.
    func focusActive() {
        guard let window = view.window, let session = activeSession else { return }
        window.makeFirstResponder(session.view)
    }

    /// Whether the keyboard is in this pane.
    var hasKeyboardFocus: Bool {
        guard let responder = view.window?.firstResponder as? NSView else { return false }
        return responder.isDescendant(of: view)
    }

    // MARK: Upkeep

    /// A tab printed something or rang the bell: it pulses if it isn't the one shown.
    private func activity(in session: TerminalSession) {
        guard Settings.pulseTabs, let index = sessions.firstIndex(where: { $0 === session }),
              index != activeIndex, !pulsing[index] else { return }
        pulsing[index] = true
        refreshTabBar()
    }

    func applySettings(themeChanged: Bool) {
        sessions.forEach { $0.applySettings() }
        view.applyBackground()
        if !Settings.pulseTabs { pulsing = pulsing.map { _ in false } }
        refreshTabBar()
    }

    /// Whether a program is running in any of this pane's tabs.
    var hasRunningJob: Bool { sessions.contains(where: \.hasRunningJob) }

    /// ⌘W on a split drop-down: ends every shell here and empties the pane (see `onEmpty`).
    func closeAllTabs() {
        for session in sessions {
            session.close()
            session.view.removeFromSuperview()
        }
        sessions.removeAll()
        pulsing.removeAll()
        onEmpty?(self)
    }

    /// Ends every shell in this pane.
    func closeAll() {
        sessions.forEach { $0.close() }
    }

    // MARK: Internals

    /// Only the selected tab of the selected pane is drawn in the full text color.
    private func markSessions() {
        for (index, session) in sessions.enumerated() {
            session.isSelectedPane = isSelected && index == activeIndex
        }
    }

    private func refreshTabBar() {
        if pulsing.count != sessions.count {
            pulsing = Array(repeating: false, count: sessions.count)
        }
        // Other panes' tabs fade like their text.
        let strength = isSelected ? 100 : Settings.inactivePaneText
        let text = Settings.textColor
        view.tabStrip.update(TabStrip.State(
            count: sessions.count, active: activeIndex, pulsing: pulsing,
            color: text.faded(strength: strength * 0.7)))
    }
}

/// A pane's tabs: one row of small slanted ticks, like ``````````, always in the first quarter of
/// the width (where tab 1's ticks always were). How far
/// apart they are says which tab you're on: tab 1 is densest, and each later tab doubles, triples, quadruples the gap
/// (\\\\  \ \ \ \  \  \  \   \   \). While a tab you're not on has something new, the ticks pulse
/// in and out until you open it. Tabs are cycled (⌘`) or picked (⌘1–⌘4) with the keyboard, not clicked.
@MainActor
final class TabStrip: NSView {
    struct State: Equatable {
        var count = 0
        var active = 0
        var pulsing: [Bool] = []
        var color = NSColor.green
    }

    /// Each tick leans like a backtick: from its top-left down to the right.
    private static let tickHeight: CGFloat = 3
    private static let tickLean: CGFloat = 1.5
    private static let tickSpacing: CGFloat = 4
    private static let tickWidth: CGFloat = 1

    private var state = State()
    private var pulseTimer: Timer?
    /// One pulse, off to full and back, in seconds.
    private static let pulsePeriod: CFTimeInterval = 1.6

    func update(_ new: State) {
        guard new != state else { return }
        state = new
        needsDisplay = true
        updatePulseTimer()
    }

    /// Redraws about 30 times a second while a tab pulses, and only while the strip is on screen.
    private func updatePulseTimer() {
        let needed = (0..<state.count).contains(where: isPulsing)
        if needed, pulseTimer == nil {
            let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.window?.occlusionState.contains(.visible) == true else { return }
                    self.needsDisplay = true
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            pulseTimer = timer
        } else if !needed {
            pulseTimer?.invalidate()
            pulseTimer = nil
        }
    }

    private func isPulsing(_ index: Int) -> Bool {
        index != state.active && index < state.pulsing.count && state.pulsing[index]
    }

    override func draw(_ dirtyRect: NSRect) {
        guard state.count > 0, state.active < state.count else { return }
        let bottom = ((bounds.height - Self.tickHeight) / 2).rounded()
        let top = bottom + Self.tickHeight
        // 0 → 1 → 0 over one period, easing in and out.
        let time = CACurrentMediaTime().truncatingRemainder(dividingBy: Self.pulsePeriod) / Self.pulsePeriod
        let glow = CGFloat((1 - cos(time * 2 * .pi)) / 2)
        // While another tab has news, the ticks dip to 30% and back.
        let pulsing = (0..<state.count).contains(where: isPulsing)
        let alpha = pulsing ? 1 - 0.7 * glow : 1
        // Always in the first quarter of the strip (tab 1's old spot): tab 1 ticks every 4 pt,
        // tab 2 every 8, tab 3 every 12, tab 4 every 16.
        let spacing = Self.tickSpacing * CGFloat(state.active + 1)
        let end = (bounds.width / CGFloat(TerminalPane.maxTabs)).rounded() - Self.tickLean
        let ticks = NSBezierPath()
        var x = Self.tickSpacing / 2
        while x <= end {
            ticks.move(to: NSPoint(x: x, y: top))
            ticks.line(to: NSPoint(x: x + Self.tickLean, y: bottom))
            x += spacing
        }
        ticks.lineWidth = Self.tickWidth
        ticks.lineCapStyle = .round
        state.color.withAlphaComponent(state.color.alphaComponent * alpha).setStroke()
        ticks.stroke()
    }
}
