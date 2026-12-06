import AppKit

/// Lays out a drop-down's panes side by side at equal widths, separated by a little empty
/// space (no lines). Which pane is selected is shown by its text color instead: see
/// TerminalPane.
final class PanesView: NSView {
    /// Empty space between panes, filled with the same translucent black as the terminals.
    private static let gapWidth: CGFloat = 10

    private var panes: [NSView] = []
    private var gaps: [NSView] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Replaces the panes shown, left to right.
    func setPanes(_ views: [NSView]) {
        for old in panes where !views.contains(where: { $0 === old }) {
            old.removeFromSuperview()
        }
        gaps.forEach { $0.removeFromSuperview() }

        panes = views
        for pane in panes where pane.superview !== self {
            pane.autoresizingMask = []   // laid out here, not by autoresizing
            addSubview(pane)
        }
        gaps = panes.dropFirst().map { _ in
            let gap = NSView()
            gap.wantsLayer = true
            return gap
        }
        gaps.forEach { addSubview($0) }
        applyBackground()
        layoutPanes()
    }

    /// The gaps match the terminals' background opacity, so they read as empty space.
    func applyBackground() {
        let color = Theme.background.withAlphaComponent(Settings.opacity).cgColor
        gaps.forEach { $0.layer?.backgroundColor = color }
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        layoutPanes()
    }

    override func layout() {
        super.layout()
        layoutPanes()
    }

    /// The width of each pane when `count` panes share `totalWidth` (the last pane also takes
    /// any leftover point, so it is never narrower than this).
    static func paneWidth(totalWidth: CGFloat, count: Int) -> CGFloat {
        let count = CGFloat(max(count, 1))
        return ((totalWidth - gapWidth * (count - 1)) / count).rounded(.down)
    }

    private func layoutPanes() {
        guard !panes.isEmpty else { return }
        let width = Self.paneWidth(totalWidth: bounds.width, count: panes.count)
        var x: CGFloat = 0
        for (index, pane) in panes.enumerated() {
            let isLast = index == panes.count - 1
            let width = isLast ? bounds.width - x : width
            pane.frame = NSRect(x: x, y: 0, width: width, height: bounds.height)
            if !isLast {
                gaps[index].frame = NSRect(x: pane.frame.maxX, y: 0, width: Self.gapWidth, height: bounds.height)
            }
            x = pane.frame.maxX + Self.gapWidth
        }
    }
}


/// One drop-down's panes, side by side, each with its own tabs (see TerminalPane). How many
/// panes fit depends on the display: every pane keeps at least 80 columns, so a 14-inch laptop
/// gets 2 and wide or ultrawide displays 3 or 4.
@MainActor
final class PanesController {
    /// Never more than this many panes, however wide the display. For more shells, open a tab.
    static let maxPanes = 2

    /// Every pane keeps at least the standard 80 columns.
    static let minimumColumns = 80

    let view = PanesView(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
    private var panes: [TerminalPane] = []
    private var activeIndex = 0
    private var begun = false
    /// The theme the tab rows were last drawn in.
    private var tabThemeID = Settings.theme.id

    init() {}

    /// The selected pane. Follows keyboard focus, so it's always the pane you're typing in.
    private var activePane: TerminalPane? {
        syncWithKeyboardFocus()
        return panes.indices.contains(activeIndex) ? panes[activeIndex] : nil
    }

    /// Every shell in this drop-down (for the quit sequence).
    var allSessions: [TerminalSession] { panes.flatMap(\.allSessions) }


    /// How many tabs in this drop-down have a program running (ssh, vim, a long command).
    var runningJobCount: Int { panes.reduce(0) { $0 + $1.runningJobCount } }

    var activeTerminalView: NSView? { activePane?.activeSession?.view }

    /// Creates the first pane the first time the drop-down appears.
    func beginIfNeeded() {
        guard !begun else { return }
        begun = true
        addPane()
    }

    /// Whether programs here get mouse input (only while this drop-down has the focus).
    var mouseReporting = false {
        didSet {
            if mouseReporting != oldValue { panes.forEach { $0.mouseReporting = mouseReporting } }
        }
    }

    /// Whether this drop-down shows its selected pane: false while another drop-down (e.g. on
    /// the other monitor) has the focus, so only one pane across all monitors looks selected.
    var isHighlighted = true {
        didSet {
            if isHighlighted != oldValue { markActive(activeIndex) }
        }
    }

    // MARK: Actions

    /// Whether the drop-down is split into as many panes as it can hold, so ⌘W closes one.
    var isSplit: Bool { panes.count >= Self.maxPanes }

    /// ⌘W: a new pane, with all four tabs, to the right of the selected one (as many as fit at 80
    /// columns, up to two). Once split, ⌘W closes the selected pane and all its tabs at once,
    /// asking first if a program is running in any of them. Beeps when another wouldn't fit.
    func split() {
        guard begun else { return beginIfNeeded() }
        if isSplit, let pane = activePane {
            if pane.hasRunningJob, !confirmClosePane() { return }
            pane.closeAllTabs()
            return
        }
        guard panes.count < panesThatFit else {
            NSSound.beep()
            return
        }
        addPane()
    }

    /// ⌘E on the selected tab.
    func clearActiveScrollback() {
        activePane?.activeSession?.clearScrollback()
    }

    /// ⌘S: the other pane; beeps when the drop-down isn't split.
    func switchPane() {
        guard begun, panes.count > 1 else { return NSSound.beep() }
        select((activeIndex + 1) % panes.count)
    }

    /// ⌘`: the selected pane's next tab.
    func nextTab() {
        guard begun, let pane = activePane else { return NSSound.beep() }
        pane.selectNext()
    }

    /// ⌘1–⌘4: a tab of the selected pane.
    func selectTab(_ index: Int) {
        guard begun, let pane = activePane, index < pane.tabCount else { return NSSound.beep() }
        pane.select(index)
    }

    func applySettings() {
        let themeChanged = Settings.theme.id != tabThemeID
        tabThemeID = Settings.theme.id
        panes.forEach { $0.applySettings(themeChanged: themeChanged) }
        view.applyBackground()
    }

    /// Ends every shell (called when Rabbit quits or the drop-down is discarded).
    func shutdown() {
        panes.forEach { $0.closeAll() }
    }

    // MARK: Fitting

    /// How many panes fit side by side in this drop-down with every pane at least
    /// `minimumColumns` wide, at the current text size: at least 1, at most `maxPanes`.
    /// Worked out from the display's width and the font (both from macOS), so nothing a
    /// program prints can change it.
    var panesThatFit: Int {
        guard let font = panes.first?.font, view.bounds.width > 0 else { return 1 }
        let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let cell = Self.cellWidth(of: font, scale: scale)
        var count = 1
        while count < Self.maxPanes {
            let width = PanesView.paneWidth(totalWidth: view.bounds.width, count: count + 1)
            guard (width / cell).rounded(.down) >= CGFloat(Self.minimumColumns) else { break }
            count += 1
        }
        return count
    }

    /// The width of one character cell, measured the way SwiftTerm does (the advance of "W",
    /// snapped to the display's pixel grid), so the column count matches what the terminal
    /// shows. Rabbit uses overlay scroll bars, which take no columns.
    static func cellWidth(of font: NSFont, scale: CGFloat) -> CGFloat {
        var characters: [UniChar] = [0x57]
        var glyphs: [CGGlyph] = [0]
        let advance = CTFontGetGlyphsForCharacters(font, &characters, &glyphs, 1)
            ? font.advancement(forGlyph: NSGlyph(glyphs[0])).width
            : font.maximumAdvancement.width
        return max(1, (advance * scale).rounded() / scale)
    }

    // MARK: Internals

    private func addPane() {
        let pane = TerminalPane()
        pane.mouseReporting = mouseReporting
        pane.onActivate = { [weak self] pane in
            guard let self, let index = self.panes.firstIndex(where: { $0 === pane }) else { return }
            self.markActive(index)
        }
        pane.onEmpty = { [weak self] empty in
            self?.removePane(empty)
        }
        let index = panes.isEmpty ? 0 : activeIndex + 1
        panes.insert(pane, at: index)
        view.setPanes(panes.map(\.view))
        markActive(index)
        pane.openAllTabs()   // after layout, so the shells start at the pane's real size
    }

    /// Removes a pane closed with ⌘W. There is always at least one pane: closing the
    /// last one opens a fresh shell.
    private func removePane(_ pane: TerminalPane) {
        guard let index = panes.firstIndex(where: { $0 === pane }) else { return }
        let wasActive = index == activeIndex
        panes.remove(at: index)
        pane.view.removeFromSuperview()
        if panes.isEmpty {
            view.setPanes([])
            addPane()
            return
        }
        view.setPanes(panes.map(\.view))
        if wasActive {
            select(max(index - 1, 0))
        } else {
            markActive(index < activeIndex ? activeIndex - 1 : activeIndex)
        }
    }

    private func select(_ index: Int) {
        guard panes.indices.contains(index) else { return }
        markActive(index)
        panes[index].focusActive()
    }

    /// The selected pane's text and tabs are the theme's normal color; the others are faded
    /// (all of them, while another drop-down has the focus).
    private func markActive(_ index: Int) {
        activeIndex = index
        for (paneIndex, pane) in panes.enumerated() {
            pane.isSelected = isHighlighted && paneIndex == index
        }
    }

    /// If keyboard focus moved to another pane some other way, follow it.
    private func syncWithKeyboardFocus() {
        guard let index = panes.firstIndex(where: \.hasKeyboardFocus), index != activeIndex else { return }
        markActive(index)
    }

    private func confirmClosePane() -> Bool {
        ConfirmWarning(
            title: "Close this window?",
            details: "A program is still running in one of this window's tabs. Closing the window will end it.",
            confirmTitle: "Close Window").run()
    }
}
