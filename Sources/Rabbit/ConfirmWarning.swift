import AppKit

/// Asks before something that ends running programs: quitting, closing a pane or tab with
/// something running in it, ending the shells on unplugged displays.
///
/// Rabbit's own panel rather than an NSAlert: an NSAlert draws its contents in a
/// separate system window that can't be hidden from screen sharing, while this panel is marked
/// hidden before it's ever on screen. Cancel is Esc and no button answers Return, so a Return
/// typed out of habit can't end an ssh session; the other button takes a click, and only after
/// a moment.
@MainActor
final class ConfirmWarning: NSObject {
    let panel: NSPanel
    private(set) var cancelButton: NSButton!
    private(set) var confirmButton: NSButton!
    private var confirmed = false

    /// How long the confirm button stays disabled after the warning opens.
    static let buttonDelay: TimeInterval = 0.6

    /// The quit warning.
    convenience init(quittingWith runningCount: Int) {
        let programs = runningCount == 1 ? "A program is" : "\(runningCount) programs are"
        self.init(title: "Quit Rabbit?",
                  details: "\(programs) still running in Rabbit (ssh, an editor or a long command, for example). Quitting ends every shell and everything running in them.",
                  confirmTitle: "Quit")
    }

    init(title: String, details: String, confirmTitle: String) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 120),
                        styleMask: [.titled],
                        backing: .buffered,
                        defer: false)
        panel.sharingType = Settings.hideFromScreenSharing ? .none : .readOnly
        super.init()
        panel.title = "Rabbit"
        panel.level = .modalPanel              // above the drop-down
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        let heading = NSTextField(labelWithString: title)
        heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize + 1)

        let explanation = NSTextField(wrappingLabelWithString: details)
        explanation.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        explanation.preferredMaxLayoutWidth = Self.width - 40

        cancelButton = makeButton("Cancel", #selector(cancel))
        cancelButton.keyEquivalent = "\u{1b}"   // Esc
        confirmButton = makeButton(confirmTitle, #selector(confirm))
        let buttonRow = NSStackView(views: [confirmButton, cancelButton])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 10

        let stack = NSStackView(views: [heading, explanation, buttonRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.setCustomSpacing(16, after: explanation)
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        buttonRow.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -20).isActive = true

        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: Self.width),
        ])
        panel.contentView = content
        content.layoutSubtreeIfNeeded()
        panel.setContentSize(content.fittingSize)
        panel.initialFirstResponder = cancelButton
    }

    private static let width: CGFloat = 420

    /// Shows the warning in the middle of the display under the pointer and waits for a click
    /// (or Esc). True means go ahead.
    func run() -> Bool {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main {
            let size = panel.frame.size
            let visible = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2))
        } else {
            panel.center()
        }
        confirmButton.isEnabled = false
        let wake = Timer(timeInterval: Self.buttonDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.confirmButton.isEnabled = true }
        }
        RunLoop.main.add(wake, forMode: .modalPanel)
        NSApp.activate()                       // e.g. quitting from the menu bar icon doesn't activate Rabbit
        // Kept alive while it's on screen: the buttons reach it through weak targets.
        withExtendedLifetime(self) { _ = NSApp.runModal(for: panel) }
        wake.invalidate()
        panel.orderOut(nil)
        panel.close()
        return confirmed
    }

    private func makeButton(_ title: String, _ action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.keyEquivalent = ""              // never Return
        return button
    }

    @objc private func cancel() { finish(false) }
    @objc private func confirm() { finish(true) }

    private func finish(_ confirmed: Bool) {
        self.confirmed = confirmed
        NSApp.stopModal()
    }
}
