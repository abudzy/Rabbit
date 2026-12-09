# Changelog

All notable changes to Rabbit. Versions follow [Semantic Versioning](https://semver.org):
**MAJOR.MINOR.PATCH**. Before 1.0, MINOR is bumped for new features or behavior changes and
PATCH for fixes. Security-relevant changes are always listed under **Security**.

## [0.43.0] - 2026-12-09

### Changed
- **The launch splash is back to the 0.40.0 look**: the ASCII rabbit with the letter-spaced
  "R   A   B   B   I   T" in near-white under it, a thin rule, then the caption.

## [0.42.1] - 2026-12-06

### Changed
- **The launch splash is back to the 0.41.0 look**: the solid half-block rabbit and caption,
  without the glow, scanlines and flicker added in 0.42.0.

## [0.42.0] - 2026-12-05

### Changed
- **The launch splash now looks like design #14 in full**: a soft phosphor glow around the
  rabbit and caption, fine CRT scanlines across them, and a faint flicker in the rabbit's
  brightness (no flicker when Reduce Motion is on). The effects are drawn over the splash
  text and go away with it when it's cleared or scrolled off.

## [0.41.0] - 2026-12-05

### Changed
- **A new launch splash**: the leaping rabbit in solid half-block pixels (`▀ ▄`), phosphor
  green that dims toward its feet, with the caption under it. The gap between its ears is
  filled in, so it no longer shows as a dark hole. The letter-spaced "R A B B I T" is gone.

## [0.40.0] - 2026-12-05

### Changed
- **A new launch splash, made of plain text**: the leaping rabbit in ASCII (`.:-=+*#%@`, lit
  from above), "R   A   B   B   I   T" letter-spaced under it with a thin rule, then the caption.
  It's ordinary terminal output, so it scrolls and clears like everything else, and the drawn
  overlay that used to sit on top of the terminal is gone.
- The shortcut keys on the splash are green like the rest of it, not red.

## [0.39.1] - 2026-12-05

### Changed
- The launch splash now reads "a drop-down terminal for macOS".

## [0.39.0] - 2026-12-05

### Changed
- **Rabbit has a Dock icon**, with the dot under it that marks a running app.
- **Clicking the Dock icon shows or hides the drop-down** on the display under the mouse, just
  like the hotkey.

## [0.38.1] - 2026-12-04

### Changed
- **The tab ticks are back in tab 1's spot**, as in 0.37.3: the row sits in the first quarter of
  the top edge, and only its spacing changes from tab to tab.

## [0.38.0] - 2026-12-04

### Changed
- **The tab ticks run across the whole top edge** instead of only its first quarter. Only the
  spacing still changes: tab 1 is dense, and tabs 2, 3 and 4 space the ticks two, three and
  four times as far apart.

## [0.37.3] - 2026-12-04

### Changed
- **The tab ticks stay in tab 1's spot.** The row of ticks always sits in the first quarter of
  the top edge, and only its spacing changes: tab 1 is dense, and tabs 2, 3 and 4 space the
  ticks two, three and four times as far apart.

## [0.37.2] - 2026-12-04

### Changed
- **⌘W opens a second window.** It splits the drop-down into two terminal windows side by
  side, and once split, closes the selected one, just as ⌘D did. ⌘D no longer does anything,
  and the hotkey may now be ⌘D. In Preferences and About, ⌘W still closes them.
- **Panes are now called windows** everywhere: the menu, Preferences, the splash and the README.
- **The tab ticks say which tab you're on by how sparse they are.** They now run across the
  whole top of the window instead of moving from quarter to quarter: tab 1 is the dense row it
  always was, and tabs 2, 3 and 4 space them two, three and four times as far apart. When a
  tab you're not on has something new, the ticks pulse.

## [0.37.1] - 2026-12-04

### Fixed
- **⌘1–⌘4 pick tabs again.** They go straight to tab 1–4 of the selected pane, alongside ⌘\`,
  which still cycles. The hotkey can't be ⌘1–⌘4.

## [0.37.0] - 2026-12-04

### Changed
- **⌘\` cycles through tabs.** It moves to the selected pane's next tab, and from the last tab
  back to the first. ⌘1–⌘4 no longer pick tabs, and the hotkey can't be ⌘\`.

## [0.36.0] - 2026-12-04

### Changed
- **Tabs are a row of backtick ticks.** The tab you're on is a row of small slanted ticks,
  like ``````````, across its quarter of the top of the pane, instead of a solid line. Pulsing
  tabs pulse their ticks.

## [0.35.0] - 2026-12-04

### Removed
- **Pinch to change the text size.** Text is always 12 pt; pinching and two-finger double-tap
  in the terminal do nothing, and the row is gone from Preferences and the README.

## [0.34.0] - 2026-12-04

### Changed
- **Tabs are a thin green line.** The tab you're on is a single 1pt line across its quarter of
  the top of the pane; the other tabs show nothing unless they pulse with new output.
- Tabs are picked with the keyboard only (⌘1–⌘4). Clicking the strip does nothing, and it no
  longer has hover highlights, tooltips or a pointing-hand cursor.

## [0.33.0] - 2026-12-04

### Changed
- **Thinner, quieter tabs.** The tab strip is 4pt tall instead of 10pt, and each tab is a thin
  bar of short segments in a dimmer green, so the tabs draw less attention away from the text.

## [0.32.0] - 2026-12-04

### Changed
- **Tabs pulse instead of turning red.** A tab you're not looking at pulses when it prints
  something or rings the bell, and stops once you open it. Turn it off in Preferences with
  "Pulse a tab when it has new output or rings the bell".
- Tabs no longer turn red while something in them runs as root.
- The version reads just "Rabbit 0.32.0" in the menu, Preferences and About, without the
  build number in parentheses.

## [0.31.0] - 2026-12-04

### Changed
- **Simpler Preferences.** What's left: background opacity, drop-down height, text color, the
  show/hide shortcut, hiding from screen sharing and opening at login. Everything else is fixed
  the way Rabbit comes: full background blur, the soft bottom edge, a blinking cursor, the visual
  bell, ⌥ Option as Meta, SF Mono, other panes' text at 75%, and the drop-down above other
  windows. Values you'd set for those are cleared.
- **⌘G is gone.** In the find bar, Return goes to the next match and ⇧Return to the previous.
- The menu bar item for ending tabs on unplugged displays is gone. Their shells keep running and
  come back when the display does, or end when Rabbit quits.

### Removed
- `scripts/build-pkg.sh` (releases ship as a zip).

## [0.30.0] - 2026-12-04

### Changed
- **Tabs can't be closed.** Every pane always has its four tabs. ⌘W no longer closes a tab
  (it only closes the Preferences and About windows), ⌘T is gone, and a shell that exits
  (`exit`, ⌃D) is replaced by a fresh one in the same tab. ⌘D still closes a whole pane.
- **⌘1–⌘4 pick a tab in the selected pane**, whichever side it's on. ⌘5–⌘8 are gone.
- **Every shortcut is under the left hand.** ⌘S switches to the other pane (was ⌘← / ⌘→),
  ⌘E clears the scrollback (was ⌘K). ⌘[ / ⌘] are gone (⌘1–⌘4 reach every tab), as are ⌘H
  (⌘⎋ already hides) and ⌘, (Preferences are in the menu bar icon). These keys, ⌘1–⌘4, ⌘D,
  ⌘F and ⌘G can no longer be chosen as the show/hide shortcut.
- **Pinch to change the text size** on the trackpad; a two-finger double-tap resets it.
  ⌘=, ⌘− and ⌘0 are gone.
- The launch splash's caption sits right under the "RABBIT" wordmark, and lists ⌘1–4 for tabs and ⌘S to switch panes.
- Installing is a download: the README and release notes say to drag Rabbit.app into
  Applications. Building from source is optional.

## [0.29.4] - 2026-12-04

### Changed
- **⌘D closes a pane.** Once the drop-down is split, ⌘D closes the selected pane and all
  of its tabs at once, instead of needing ⌘W for each tab. If a program is still running in
  any of them, Rabbit asks first. The Tab menu item reads "Close Pane" while split.

## [0.29.3] - 2026-12-04

### Changed
- The launch splash shows the version on its own line, centered under "a drop-down terminal".

## [0.29.2] - 2026-12-04

### Changed
- The launch splash and the About window now describe Rabbit simply as a drop-down terminal.
- The Preferences note about root now matches the tab bars ("a red tab", not "a red tab number").

## [0.29.1] - 2026-12-04

### Fixed
- **Clicking a web link opens it.** Links only opened with ⌘-click, so a plain click on a
  URL did nothing. Now a single click on an http or https address opens it in your browser,
  and the link is underlined while the pointer is over it. Double- and triple-clicks still
  select text without opening the link again, and dragging across a link selects it. As
  before, only web links open: local files, `file:` URLs and other schemes never do.

## [0.29.0] - 2026-12-04

### Changed
- **Every pane opens with all four tabs.** The first drop-down, each new pane (⌘D), and the
  fresh pane after the last one closes now start with four shells, so all four tab bars are
  across the top from the start, as if ⌘T had been pressed three times. The first tab is
  shown. Closing tabs works as before, and ⌘T reopens one.

## [0.28.1] - 2026-12-04

### Changed
- The **Other panes' text** slider in Preferences is now called **Inactive text brightness**.
  It works the same way and keeps your setting.

## [0.28.0] - 2026-12-04

### Changed
- **The scroll wheel and trackpad always scroll the terminal under the pointer.** Scrolling
  used to work only while Rabbit was the active app. But the drop-down can have the keyboard
  while macOS still treats Rabbit as being in the background (since macOS 14 an app can only
  ask to come to the front), so scrolling up through Claude Code's output often did nothing,
  even right after typing in it. Now it scrolls whether or not the drop-down is focused, like
  any Mac window. Full-screen programs that read the mouse get the wheel the same way. Clicks
  still reach a program only while its drop-down is focused.

## [0.27.0] - 2026-12-04

### Fixed
- **Scrolling works after you come back from another app.** Clicking into a drop-down gave
  it the keyboard but left Rabbit in the background (the drop-down never activates Rabbit by
  itself), and the scroll wheel only works while Rabbit is the active app, so it did nothing,
  in Claude Code and everywhere else, until the drop-down was reopened with the shortcut.
  A click or key press in a drop-down now makes Rabbit the active app.

## [0.26.3] - 2026-12-04

### Fixed
- **Dragging a screenshot thumbnail onto Rabbit works from any monitor.** The thumbnail's
  drag points at a file in a temporary folder that macOS deletes as soon as the screenshot
  moves to the Desktop, which happened before a program could read the path, especially when
  the thumbnail (always shown on one monitor) was dragged to Rabbit on another. Rabbit now
  saves the screenshot's image itself as a private PNG (like a pasted image) and types that
  path, whenever a dropped file is only promised or no longer there.
- A drag passing over the drop-down's soft bottom edge no longer makes the drop-down briefly
  let the mouse through, so the drop still lands in the terminal.

## [0.26.2] - 2026-12-03

### Fixed
- **The scroll wheel no longer scrolls through your past prompts in Claude Code.** While
  Claude Code was working, scrolling up could step back through earlier prompts instead of
  scrolling the response, because the wheel was being sent as arrow keys. The wheel now never
  becomes arrow keys; use the arrow keys themselves to recall prompts. Full-screen programs
  that read the mouse (Claude Code, htop, vim with `mouse=a`, `less --mouse`) still scroll
  with the wheel; ones that don't no longer scroll with it.

### Security
- SwiftTerm fork updated to rabbit-1.99.4-8: `CSI ? 1007 h` (alternate scroll mode) is
  ignored, so a program can't have the wheel type keys into it.

## [0.26.1] - 2026-12-03

### Fixed
- **Drag and drop onto a terminal.** Dropping files (from Finder or the screenshot thumbnail)
  types their escaped paths; dropping an image (from a browser, Preview, Photos' image data)
  saves it as a private PNG and types its path, so Claude Code can attach it; dropped text is
  cleaned like a paste. The pane you drop on is selected.

### Security
- Drops go through exactly the same checks as ⌘V: control and invisible characters stripped,
  4 MB text cap, images re-encoded to PNG with the same size caps and private folder, file
  names with hidden characters refused.

## [0.26.0] - 2026-12-03

### Changed
- **⌘V never shows a dialog.** Text, multi-line included, pastes straight in. The paste
  warning is gone.

### Added
- **Paste images.** An image on the clipboard (a ⌃⇧⌘4 screenshot, an image copied from a
  browser or Preview) is saved as a PNG and its path is pasted, so Claude Code and other
  programs that take image paths can attach it.
- **Paste files.** Files copied in Finder paste as their full paths, escaped for the shell.

### Security
- Pasted text still has control characters and invisible / direction-changing Unicode removed,
  now silently (emoji keep their joiners and selectors). Pastes over 4 MB are still refused.
  Bracketed paste still keeps zsh from running a pasted line until you press Return; other
  shells may run it at once.
- Pasted images are decoded and re-encoded as plain PNG (no camera or location metadata), size
  capped (64 MB, 100 megapixels), written with `O_EXCL | O_NOFOLLOW` mode 600 into
  `$TMPDIR/rabbit-pastes` (mode 700, ownership checked), and the folder is deleted at quit and
  at launch.
- File paths with control or invisible characters in their names aren't pasted (Rabbit beeps).

### Internal
- Removed `PasteWarning.swift`.

## [0.25.0] - 2026-11-29

### Changed
- **The launch splash grows and shrinks with the drop-down.** The rabbit and the "RABBIT"
  wordmark are now drawn in square pixels over blank lines left for them, sized to fill the
  space the first terminal has at launch (up to 40 rows), instead of being fixed-size text.
  A 30% drop-down shows them small, a tall one shows them big, and they shrink to fit a
  narrow pane. The caption under them is still ordinary text.
- The drawing scrolls with the terminal's output and goes for good once its lines are cleared
  (⌘K, `clear`) or overwritten. It's hidden while a full-screen program (vim, less) is up, and
  it never takes clicks.

### Internal
- SwiftTerm fork pinned to `rabbit-1.99.4-7` (5bf59f5), which adds four read-only accessors
  (line anchors, a line's text, cell size) so Rabbit can keep the splash on its lines.
- Removed the text-art generator (`Art/splash/make-splash-art.swift`); the rabbit is drawn
  from the outline in `Art/rabbit.svg`.

## [0.24.0] - 2026-11-29

### Changed
- **A smaller launch splash that fits a 30% drop-down.** The rabbit is now at most 28
  columns × 8 rows (it was up to 76 × 23), and the "RABBIT" wordmark is a 3-row lit pixel font
  with a drop shadow (it was 6 rows). With the caption the whole splash takes 18 rows, so the
  rabbit and the wordmark both show in a drop-down at 30% of the screen's height. In a shorter
  drop-down the rabbit first loses the blank line above the wordmark, then shrinks (24 and 20
  columns wide); below 15 rows only the wordmark and caption show.

## [0.23.0] - 2026-11-29

### Fixed
- **The first terminal after launch is no longer faded.** When Rabbit started, the splash
  terminal was drawn in the "other panes" text strength (as if another pane were selected)
  until the drop-down was hidden and shown again. It now starts in the full text color.

## [0.22.0] - 2026-11-28

### Changed
- **Every shortcut is two keys at most** (⌘ and one other), so getting around never needs a
  third finger:
  - **⌘1 – ⌘8** go straight to any of the drop-down's 8 terminals: ⌘1–⌘4 are the left pane's
    tabs, ⌘5–⌘8 the right pane's. It works from either pane; a key for a tab that isn't
    open beeps. Each tab's tooltip shows its key.
  - **⌘← / ⌘→** move to the left / right pane.
  - **⌘[ / ⌘]** switch to the previous / next tab in the selected pane (they used to switch
    panes; ⌘⇧[ / ⌘⇧] are gone).
  - Find Previous no longer has a shortcut (⌘⇧G); it's still in the Edit menu and the find
    bar. ⌘= enlarges text (⌘+ still works too).
- The tabs look the same as in 0.21.0.

## [0.21.0] - 2026-11-28

### Changed
- **Tabs are thin bars.** The dots are gone. Along the top of each pane is a thin bar for each
  tab, a quarter of the pane wide: the tab you're on is bright, the others dim, and the next
  free quarter holds a faint outline that opens a new tab. Click anywhere in a quarter (the
  pointer turns into a hand) to pick that tab; bars brighten under the pointer. The strip is
  10 pt tall, down from 18, so the terminal gets a little more room.
- **At most 2 panes per drop-down**, each with up to 4 tabs: 8 shells per display. ⌘D beeps
  once there are two. Each pane still needs at least 80 columns.

### Security
- Red now means root and only root: a tab running as root has a red bar (bright when it's the
  tab you're on), instead of a red ring around a dot that could be confused with the red
  "current tab" dot.

## [0.20.0] - 2026-11-27

### Changed
- **Tabs span the pane.** Each pane's tabs are now a slim strip across its full width, above
  the terminal: a faint hairline with a dot strung on it for each tab (green, the one you're
  on red) and a **+** for another. The width is split into quarters, one per tab, and a click
  anywhere in a quarter picks that tab, so every target is a quarter of the pane wide. Dots
  never move as tabs come and go; a dot grows and brightens under the pointer. The frosted
  corner capsule from 0.19.2 is gone.
- A tab running as root still gets a red ring around its dot.

## [0.19.2] - 2026-11-27

### Changed
- **Tab dots, refined.** They sit on a small capsule of frosted glass (the terminal blurs
  behind it) instead of a black patch. The tab you're on is a short red capsule rather than a
  red dot; switching tabs smoothly shrinks one and stretches the other. Dots grow and brighten
  under the pointer.
- **Much easier to click:** each tab's click area is the full height of the strip and 18–28 pt
  wide, though the marks stay small, and clicks between marks never reach the terminal.
- At rest the strip sits back a little (70%) and comes up to full while the pointer is over it
  and briefly after the tabs change. Root rings always stay at full brightness.

## [0.19.1] - 2026-11-27

### Changed
- **Tabs are dots.** Each pane shows its tabs as small dots floating in its top-right corner,
  instead of a numbered row above it, so the shell gets its full height back. Every tab is a
  green dot and the one you're looking at is red; a dim **+** after them opens another tab and
  lights up under the pointer. Click a dot to switch. Up to 4 tabs per pane (⌘1–⌘4).

### Security
- A tab running as root now gets a **red ring** around its dot (the red dot itself means the
  tab you're on). Like before, every pane's dots are always shown, so a root shell in a tab
  you're not looking at is still visible.

## [0.19.0] - 2026-11-27

### Changed
- **Tabs belong to panes now.** Instead of one row of tabs for the whole drop-down (each tab
  holding panes), every pane has its own tabs, up to 8, in a slim numbered row that's always
  shown above it. The row ends with a dim **+** for a new tab, which lights up under the
  pointer (red stays reserved for the root warning). ⌘T opens a tab in the selected pane,
  ⌘1–⌘8 and ⌘⇧[ / ⌘⇧] switch the selected pane's tabs, and ⌘W closes the selected tab (a pane's
  last tab closes the pane). ⌘D still adds a pane, now with one tab.
- The other panes' tab rows fade with their text, but never below 45%, so they can always be
  found even with "Other panes' text" at 0%.

### Security
- The root warning is easier to see: a tab running as root is red in its pane's tab row, which
  is always shown, including for tabs you're not looking at.

## [0.18.2] - 2026-11-27

### Changed
- **Splash:** the "RABBIT" wordmark now comes first. The rabbit shrinks to make room for it, so
  it shows in drop-downs at the default height too (0.18.1 needed about 28 rows, so most
  drop-downs never showed it). With very little room, the wordmark and caption show without a
  rabbit.

## [0.18.1] - 2026-11-27

### Changed
- **Splash:** a 3D "RABBIT" wordmark (old-school ANSI Shadow lettering, lit from above like the
  rabbit) now sits under the rabbit, above the caption, which no longer repeats the name. It
  shows under the three largest rabbits when the terminal is tall enough; otherwise the splash
  is the rabbit and caption as before.

## [0.18.0] - 2026-11-27

(0.17.0 and 0.17.1 were withdrawn; this skips those numbers so no version means two different builds.)

### Changed
- **Other panes' text** is a new slider in Preferences (0–100%): 100% shows the panes you're not
  typing in in exactly the text color, 0% fades their text away completely. The default is 75%,
  less washed out than before, so logs in other panes are easier to read. Restore Defaults puts
  it back to 75%, and the color picker's preview follows it.

## [0.16.0] - 2026-11-27

A full security audit: four independent reviews (shells and input, windows and privacy, the
SwiftTerm fork, build and release) and the fixes for what they found. Nothing high-severity was
found.

### Security
- **Keyboard:** when one drop-down hides (its monitor unplugged, say), Rabbit no longer moves
  the keyboard to another drop-down unless the hidden one had it, so typing in another app (a
  password, say) can't suddenly land in a shell. While a drop-down slides away, ⌘W, ⌘T, ⌘D and ⌘K
  no longer act on it. The "shortcut is taken" message no longer pops up at login; the menu bar
  menu shows it instead.
- **Escape sequences** (SwiftTerm fork, rabbit-1.99.4-6): a program can no longer exhaust memory
  (and end every shell) by streaming bytes into an unfinished escape sequence. Concealed text
  is shown, so ⌘C and ⌘-click links match what's on screen. All OSC sequences are dropped, and
  programs can no longer change what the Delete key sends, switch to a national character set
  (which made `|` show as `f`), or get title reports. The device-attributes answer is generic.
- **Copying:** a selection is dropped when a program rewrites the text under it, so ⌘C can't copy
  something other than what you selected. Copies leave out control characters, DEL and
  invisible tag characters.
- **Pasting:** control characters are removed from every paste, whichever button you click.
  Long runs of spaces show as a count and a cut-short preview always shows the last line, so a
  second command can't be pushed out of view. Pastes over 64 KB always ask; over 4 MB are
  refused. The preview is always shown left to right.
- **Links:** only plain printable-ASCII web links open on ⌘-click; anything else beeps, so
  SwiftTerm's "Link blocked" alert (which screen sharing could see) never appears.
- **Confirmations:** closing a pane or tab with a program running, ending the shells on
  unplugged displays, and quitting all use Rabbit's own dialog, hidden from screen sharing,
  where Return never confirms and the confirm button wakes up after a moment.
- **Shells:** the ssh agent socket is accepted only if it's macOS's own (`launchctl setenv
  SSH_AUTH_SOCK` can no longer point ssh at a fake agent). The shell inherits no open files
  from Rabbit, and its terminal is readable and writable by you alone. Signals go through
  SwiftTerm's reaper, never to a reused process ID. Quitting force-kills, after half a second,
  any shell or job that ignored the hang-up.
- **Root warning:** checks the real and saved user too, and a failed process-table read keeps
  the warning instead of clearing it.
- **Find:** what you search for is kept in memory only (it used to sit in a private pasteboard
  in the system's pasteboard server), and ⌘K clears it.
- **macOS features turned off:** Start Dictation and Emoji & Symbols in the Edit menu, automatic
  window tabbing, and Mission Control / App Exposé thumbnails of the drop-down. A second copy of
  Rabbit can't be started.
- **Release process:** the last release is recorded on the releasing Mac
  (`~/.config/rabbit/last-release`), not taken from tags, so a pushed tag can't hide changes from
  the release checks. Any change outside Rabbit's Swift sources and docs needs a deliberate
  review; `Package@swift-*.swift` and `.swiftpm/` are refused. The scripts restart with an empty
  environment. The entitlement, Info.plist and library checks parse instead of pattern-matching.
  Packages are built only from the recorded release. The install steps unpack to a fresh
  folder, check the signature and replace the whole app.

## [0.15.0] - 2026-11-27

### Added
- Quitting asks first while a program is still running in any pane (ssh, an editor, a long
  command), on any display: "Quit Rabbit? 2 programs are still running". With only idle shells,
  Rabbit quits at once as before. Cancel is Esc; Quit takes a click.

### Changed
- Opened at login, Rabbit waits in the menu bar for the show / hide shortcut instead of
  dropping down, so it doesn't take the keyboard as you log in. Opened by hand, it drops down
  as before.
- The default text size is 12 pt (was 14). Only a size you haven't changed picks this up; ⌘0
  and Restore Defaults now go to 12.

### Security
- Keys typed just after logging in (into a password manager unlock, for example) can no longer
  land in a shell, and possibly its history, because Rabbit grabbed the keyboard on launch.
- The quit warning is Rabbit's own dialog, hidden from screen sharing like the drop-down, and no
  button answers Return.

## [0.14.2] - 2026-11-27

### Fixed
- The splash title line ("Rabbit · a security-first drop-down terminal · vX.Y.Z") is full
  Phosphor Green instead of the washed-out green of unselected panes.

## [0.14.1] - 2026-11-27

### Changed
- The launch splash is always Phosphor Green, Rabbit's own color, whatever text color is chosen
  in Preferences.

## [0.14.0] - 2026-11-27

### Changed
- The four color themes are replaced by one **Text color** you choose. Phosphor Green stays the
  default. In Preferences, the Text color button opens a picker with a color wheel and a
  brightness slider, red, green and blue (0–255) as sliders and numbers, and a hex field; the
  terminal changes as you pick, and Cancel puts the old color back. **Reset** (or "Phosphor
  Green" in the picker) goes back to the default. Unselected panes still show a washed-out
  version of the color.
- A theme chosen before (Amber, Ice Blue, Paper White) carries over as its text color.

### Security
- The picker is Rabbit's own, not macOS's color panel: that panel looks for third-party color
  picker plug-ins to load into the app, keeps color lists in ~/Library/Colors, and has an
  eyedropper that reads the screen. The color is stored as six hex digits and checked on every
  read, and it's never darker than pure blue, so text can't be made to vanish into the black.

## [0.13.0] - 2026-11-27

### Added
- **Keep the drop-down above other windows** in Preferences (on by default, which is how Rabbit
  has always worked). Off, the drop-down is an ordinary window that other apps' windows can
  cover, and the show / hide shortcut brings a covered drop-down to the front instead of hiding
  it; press it again to hide.
- **Restore Defaults…** in Preferences puts every setting back to how Rabbit comes, after asking:
  the look, font, show / hide shortcut and checkboxes, and hiding from screen sharing turns back
  on. Open at login stays as it is.

### Changed
- New default look: background opacity 55% (was 35%) and drop-down height 30% of the screen (was
  29%); blur stays at 100. Only settings you haven't changed pick these up; Restore Defaults
  applies them to the rest.

## [0.12.6] - 2026-11-27

### Changed
- The launch splash shows its shortcuts (the show/hide hotkey, ⌘T, ⌘D, ⌘,) in the same red as a
  root tab's number, so they stand out from their descriptions, which keep the hint color.

## [0.12.5] - 2026-11-27

### Fixed
- The drop-down takes the keyboard as soon as it appears, at launch and on the hotkey. Since
  macOS 14 an app can only ask to come to the front and the frontmost app can refuse, so at launch
  ⌘D (or typing) went to whatever app was in front even though the drop-down was showing. The
  drop-down is now a non-activating panel (like Spotlight's) and passes Rabbit's menu shortcuts
  (⌘D, ⌘T, ⌘W, ⌘C, ⌘V…) to its own menu while another app is still frontmost. Clicking another
  app's window still hands the keyboard to that app.

## [0.12.4] - 2026-11-27

### Changed
- The launch splash rabbit is drawn in block elements (▀ ▄ ▌ ▐, eighths and quadrants) instead of
  keyboard characters: a smooth silhouette and a rounded, lit body shaded in true gradients, each
  cell holding two shades (its block's and its background's) from black up to the theme's color.
  SwiftTerm draws these blocks itself as exact rectangles, so they meet without gaps at any font
  size. Six sizes (76 columns down to 24); a drop-down of 15 rows or more now shows a rabbit.

## [0.12.3] - 2026-11-27

### Changed
- The launch splash is the leaping rabbit from the logo, without the "RABBIT" lettering: drawn in
  ordinary keyboard characters, with a smooth outline traced in stroke characters (_ - ~ ' . , / \
  ( ) and the like) and a body that looks rounded, lit from the upper left and shaded from black up
  to the theme's color in both the characters' color and how dense they are. The largest of five
  sizes (76 columns down to 32) that fits the drop-down is shown above the caption; a drop-down
  too short for any of them shows the caption alone. The art is generated from Art/rabbit.svg by
  Art/splash/make-splash-art.swift.

## [0.12.2] - 2026-11-27

### Changed
- The launch splash fits in 80 columns: a smaller rabbit above "RABBIT" instead of a large one
  beside it, so a split pane (never narrower than 80 columns) shows it whole. In a drop-down too
  short for the rabbit (fewer than 24 rows), the letters and caption show alone, so nothing
  scrolls off the top.

## [0.12.1] - 2026-11-27

### Fixed
- The launch splash no longer turns into a jumble when its pane gets narrower (⌘D split): its
  lines are cut at the pane's edge instead of re-wrapped, and show whole again when the pane is
  wide enough. SwiftTerm fork: rabbit-1.99.4-4 (host-marked lines keep their width; output
  can't set the mark).

## [0.12.0] - 2026-11-27

### Added
- Launch splash: the leaping-rabbit logo beside "RABBIT" in extruded 3D block letters, in the
  current theme's colors, with the version and a few shortcuts. Shown once per launch, only in
  the first terminal (new tabs, panes and other displays' drop-downs start plain). Narrow panes
  get the letters alone. It's fixed text written by Rabbit (24-bit color codes only), ordinary
  scrollback that ⌘K clears.

## [0.11.0] - 2026-11-27

A full security audit (three independent reviews: Rabbit's code, what program output can reach in
SwiftTerm, and the build and release chain) and everything it found.

### Security
- **Crash fixed:** a program or ssh host could crash Rabbit (every tab and session) by printing a
  long run of wide characters and a scroll sequence around a one-column resize. Fixed in
  SwiftTerm's reflow code.
- **Memory blow-up fixed:** about 60 KB of output (a letter followed by thousands of accent marks)
  used to cost over 2 GB for the life of the tab. A character cell now keeps at most 32 marks.
- **Fewer replies:** Rabbit no longer answers queries that identify the terminal or leak state
  into the shell's input: XTVERSION (which told every ssh host "SwiftTerm rabbit-1.99.4"),
  secondary device attributes, DECRQSS, terminfo queries (XTGETTCAP), the old VT status reports,
  pixel sizes and "is the window visible". What programs need is still answered.
- **Removed from what output can reach:** Kitty graphics (now discarded unbuffered), the Kitty
  keyboard protocol (five bytes could change what Ctrl-C and Return send), titles, directories,
  notifications, progress bars and shell-prompt markers, the title stack (unbounded, quadratic),
  rectangle and column operations and character protection, 8-bit replies, 80/132-column switching.
- **Right-to-left reordering is off:** text always shows in the order it was printed, so output
  can't make text look different from what it is.
- **Mouse:** programs get clicks, scrolling and pointer movement only in the drop-down you're
  using. The click that brings a drop-down forward only selects the pane, now also when Rabbit was
  in the background (it's decided by time, not by event order).
- **Soft fade:** clicks on it go to the window underneath, instead of pulling the keyboard into the
  terminal.
- **While the drop-down slides away** it takes no more keystrokes or clicks.
- **Paste warning:** shows every line break (a lone carriage return used to be hidden), flags tabs,
  says how much of a long paste the preview leaves out, and its paste buttons only accept a click a
  moment after it opens. "Paste Exactly As Is" is now "Paste With Hidden Characters".
- **Close pane / tab:** Return no longer confirms closing a pane with a running program.
- **Shortcut:** must include ⌘ or ⌃ (⌥ alone types characters on many keyboards) and can't be an
  everyday shortcut (⌘C, ⌘V, ⌃C…). Its label is worked out from the real key, so a planted
  preference can't show one shortcut while using another. The recorder only listens to keys typed
  into Preferences, and stops when you click away.
- **Fonts:** only monospaced fonts that come with macOS (in the protected system folder), with
  sane proportions; fonts anything could drop into your Fonts folder aren't used.
- **Find** keeps your searches in Rabbit (a private pasteboard, not the system-wide one); **⌘C**
  copies stay on this Mac (not sent through Universal Clipboard); **Look Up** is off.
- **Root warning** checks every process in the foreground job (so `cat f | sudo tee x` counts) and
  reads the terminal through a fresh descriptor; the force-kill after closing a pane can only hit
  that same shell.
- SwiftTerm's debugging switches (`SWIFTTERM_*`) are cleared from Rabbit's environment at launch;
  the screen-sharing check asks about Rabbit's own window only.
- **Build and release:** the app is stripped and exports no symbols (no build paths or your user
  name inside; half the size). The build refuses to finish unless the signed app has no
  entitlements, the Hardened Runtime, only expected Info.plist keys and only system libraries, and
  the SwiftTerm checkout is the exact pinned commit. Scripts use only system tools. `release.sh`
  lists every commit since the last release and stops for review when build-defining files
  changed. The release zip carries no Mac metadata.
- **SwiftTerm fork:** macOS 14 minimum (no back-deployment compatibility code, which used a
  private system call), a patch check that covers every change (unpatched SwiftTerm fails it), and
  an update script that stops for review before running any new upstream code.

## [0.10.0] - 2026-11-26

### Added
- Visual bell (on by default): when a program rings the bell, the pane flashes softly in its
  text color instead of the system beep. At most twice a second, however fast the bell rings.
  Turn it off in Preferences to get the beep back.
- Font menu in Preferences: SF Mono (the default) or any monospaced font already installed on
  this Mac. Rabbit only asks macOS for installed fonts and never loads font files itself; a font
  name that isn't an installed monospaced font falls back to SF Mono.

### Changed
- Default drop-down height is 29% of the screen (was 25%); opacity 35% and blur 100 stay the
  defaults. Settings you've already changed in Preferences are kept.

## [0.9.2] - 2026-11-26

### Fixed
- With drop-downs open on several monitors, only one pane looks selected: the one in the
  drop-down you're typing in. Panes on the other monitors are all washed out, and each
  drop-down remembers its selected pane for when you go back to it. While Preferences or another
  app is in front, the drop-down you used last keeps the highlight.

### Added
- Preferences: "Soft fade at the bottom of the drop-down" (on by default). Off gives the
  original look: a hard bottom edge with a window shadow.

## [0.9.1] - 2026-11-26

### Fixed
- The soft bottom edge is a real fade now: 56 pt tall (was 28) and eased instead of a straight
  ramp, so it starts and ends without a visible line. The background and the blur fade together
  on the same curve, entirely below the terminal, so the text is never touched.

### Changed
- The terminal font is SF Mono, Apple's monospaced system font (as in Terminal.app and Xcode),
  instead of Menlo. It's built into macOS, with real bold and italic. Retina displays get the
  same number of columns as before; non-Retina displays a few fewer (a 2560-wide display still
  fits 3 panes of 94 columns).

## [0.9.0] - 2026-11-26

### Added
- A soft bottom edge: instead of ending in a hard line, the drop-down's background and blur
  fade away over 28 pt below the terminal. The terminal keeps its full height, and the window
  shadow (which drew a line there) is gone.

### Changed
- The background blur is now Apple's own blur (`NSVisualEffectView`), which can fade out with
  the soft edge. The 0–100 setting blends macOS's blur in and out rather than changing the blur
  radius, so blur looks a little different than before. It stays on when another app is in
  front.

### Security
- Rabbit no longer makes any undocumented macOS calls: the old blur's private
  `CGSSetWindowBackgroundBlurRadius` call (and its `dlopen` / `dlsym` lookup) is removed.

## [0.8.2] - 2026-11-26

### Changed
- New defaults: background opacity 35% (was 85%), background blur 100 (was 0, off) and
  drop-down height 25% of the screen (was 45%). Settings you've already changed in Preferences
  are kept.
- The default show / hide shortcut is now **⌘⎋** (Command + Escape, was ⌃`): it sits under the
  same hand as ⌘T (new tab) and ⌘D (split), and macOS itself doesn't use it. Plain Esc still
  goes to the terminal. If you chose your own shortcut, it's kept.
- The shortcut recorder in Preferences can record ⌘⎋ (and ⌥⎋, ⌃⎋); Esc on its own still cancels.

## [0.8.1] - 2026-11-26

### Fixed
- With drop-downs open on two monitors, one click now selects a pane (or a tab) in the drop-down
  that isn't in front. Before, the first click only brought that window forward and a second
  click was needed.

### Security
- The click that brings a drop-down forward selects the pane but isn't passed to the program
  running in it, so a click meant to focus can't also press something in a program that uses
  the mouse (htop, mc, vim). Every later click works as usual.

## [0.8.0] - 2026-11-26

### Added
- Built-in color themes: Phosphor Green (default), Amber, Ice Blue and Paper White. Panes that
  aren't selected show a washed-out version of the theme's color, as with the green before.
- Hide Rabbit from screen sharing, recordings and screenshots. Covers the drop-down and the
  paste warning, which shows the clipboard. It can be paused in Preferences to share or
  screenshot the terminal on purpose, but that's never saved: it's on at every launch.
- Preferences: Use ⌥ Option as Meta (on, as before) and Blinking cursor (on, as before).
- Releases are signed with a dedicated release key that never leaves the release Mac. The
  signature covers the checksum file, which names the zip and its version; `ssh-keygen -Y
  verify` against a saved, confirmed `release-signers` checks a download (see README).

### Changed
- The drop-down stays until you hide it on purpose (the shortcut, ⌘H, or the menu bar menu).
  Clicking the menu bar, another app or another window no longer hides it; it stays over other
  apps' windows. Rabbit's Preferences and About windows open above it.
- Showing and hiding is a fast window-shade slide with a fade (0.16 s in, 0.13 s out). With
  "Reduce motion" on in macOS it only fades.

### Removed
- The "Hide the drop-down when you switch to another app" setting.

### Security
- The paste warning is now Rabbit's own dialog instead of a standard alert: on recent macOS an
  alert draws into a system window that can't be hidden from screen capture, and this one shows
  the clipboard. Same rules as before: Esc cancels, Return never pastes.
- Hiding from screen sharing is kept in memory only, so a preferences file or `defaults write`
  can't switch it off; before each show Rabbit asks the window server that the drop-down really
  is hidden.
- Secure Keyboard Entry turns on the moment a drop-down gets focus (only turning it off waits
  for focus to settle).
- Themes are a fixed, compiled-in list; there are no theme files to load or parse, and a stored
  theme name that isn't one of the four falls back to Phosphor Green.
- Turning screen-sharing protection off and back on gives the drop-down a fresh window: macOS
  silently ignores hiding a window again once it has been shared. Shells are unaffected.
- The build removes the binary's library search paths (`LC_RPATH`, including one pointing into
  the build machine's Xcode) and refuses to build if anything is ever linked through `@rpath`.
- A zip swapped on GitHub by anyone without the release key now fails verification (before,
  the only check was a SHA-256 published next to the zip), as does an older release renamed as
  a newer one. `release.sh` refuses to release if `release-signers` changed unexpectedly or isn't
  exactly one line in the expected form, and removes the local tag if a release fails partway.
- The paste warning's preview is capped by displayed length (hidden characters spelled out
  count in full), so a paste full of invisible characters can't push its buttons off screen.

## [0.7.0] - 2026-11-26

### Added
- Background blur (0–100) in Preferences: blurs whatever is behind the drop-down, visible when
  the background opacity is below 100%. Off by default.

### Changed
- How many panes a tab can have now depends on the display: every pane keeps at least 80
  columns (the standard terminal width), up to 4 per tab. At 14 pt that's 2 on a 14-inch
  MacBook Pro or a 27-inch 4K at "looks like 1920 × 1080", 3 on a QHD 2560 × 1440 display and
  4 on a 34-inch ultrawide. Smaller text fits more, larger text fewer. Existing panes are never
  closed when the text gets larger.

### Security
- The pane count is worked out from the display's width and the font, both from macOS; nothing
  a program prints can change it. Shells stay bounded: at most 4 per tab, 9 tabs per drop-down.
- Blur uses one undocumented macOS call, `CGSSetWindowBackgroundBlurRadius` (as iTerm2 and
  Ghostty do; there's no public API for an adjustable blur). It's looked up only in Apple's
  already-loaded CoreGraphics (nothing is loaded from disk) and only ever receives Rabbit's own
  window and a 0–100 number from Preferences. If macOS removes it, the setting is greyed out.
- Paste warning: Return no longer pastes. Cancel is Esc and the paste buttons need a click, so
  a Return typed out of habit (or before the warning appeared) can't run a multi-line paste.
- Paste protection also catches anything Unicode marks as invisible (default-ignorable and
  format characters, line / paragraph separators U+2028 / U+2029), not just a fixed list.
- The shell's environment is built from an allowlist instead of removing a few known-bad
  variables, so nothing set by `launchctl setenv` or whatever launched Rabbit (`ZDOTDIR`,
  `BASH_ENV`, `PROMPT_COMMAND`, `NODE_OPTIONS`, …) reaches the shell. `PATH` starts from the
  system default and `TMPDIR` comes from macOS.
- ⌘-click opens web links (http / https) only. Local files, `file:` URLs and other schemes are
  refused, so output can't get a click to open a `.fileloc`, disk image, profile or app handler.
- Builds use only the dependency versions pinned in `Package.resolved` and fail rather than
  re-resolve.

## [0.6.2] - 2026-11-26

### Changed
- At most 2 panes per tab (was 3). Three panes left only about 59 columns each on a 14-inch
  MacBook Pro; two leave about 89. For more shells, open a new tab with ⌘T.

### Removed
- The Drop-down width setting. The drop-down always spans the full width of the display; use
  two panes to split it.

### Security
- Fewer shells at once: at most 2 panes × 9 tabs = 18 terminals per drop-down (one drop-down
  per monitor), down from 27.
- One less setting: less code reading stored preferences.

## [0.6.1] - 2026-11-26

### Changed
- Panes are minimal: no outlines or divider lines, just a little space between them. The
  selected pane's text is the normal phosphor green and the other panes are a washed-out green.
- With panes, the root warning is the red tab number (the red pane outline is gone with the
  other outlines).

## [0.6.0] - 2026-11-26

### Added
- Panes: ⌘D splits a tab into side-by-side panes, up to 3 per tab, each with its own shell.
  ⌘[ / ⌘] or a click moves between them, ⌘W closes the selected pane (a tab's last pane closes
  the tab), and typing `exit` closes that pane. The selected pane has a thin green outline.
- Drop-down width (50–100% of the screen, centered) in Preferences, for wide and ultrawide
  displays. The default stays full width.

### Security
- Each pane is the same hardened terminal as a tab, so panes add no new parsing of untrusted
  input. Keyboard input goes only to the selected pane; there's deliberately no broadcast input.
- The root check covers every pane: the tab number turns red if any of its panes runs as root,
  and that pane gets a red outline.

### Changed
- ⌘W closes the selected pane instead of the whole tab.
- Shell exiting in a background tab no longer switches you to another tab.

## [0.5.2] - 2026-11-26

### Security
- Inline images (iTerm2 OSC 1337) are removed. Any output, such as a file you `cat` or an ssh
  host, could send one, and SwiftTerm handed its bytes to macOS's image decoders.
- Programs can no longer change Rabbit's colors (OSC 4, 10, 11, 12 and their resets), so output
  can't recolor the terminal or hide text by matching it to the background. Programs can still
  print their own text in color.
- Sixel images are removed (SwiftTerm decoded them even though Rabbit never advertised them).
- Clipboard escape sequences (OSC 52, Kitty) are now dropped inside SwiftTerm as well as refused
  by Rabbit.
- SwiftTerm has no settings for these, so Rabbit now builds on a patched copy,
  [abudzy/SwiftTerm-Rabbit](https://github.com/abudzy/SwiftTerm-Rabbit): SwiftTerm 1.99.4 plus
  a 13-line patch, a check that proves each sequence is blocked, and an update script.

## [0.5.1] - 2026-11-26

### Removed
- The intro. A new drop-down now opens straight to the shell prompt, and its Preferences
  checkbox is gone.
- "Follow the white rabbit." everywhere else too: the Preferences header, the About window, and
  the GitHub preview image.

### Changed
- `scripts/make-icons.sh` now produces the same files on every run.

## [0.5.0] - 2026-11-26

### Added
- Paste protection: a paste containing line breaks, control characters, or invisible /
  direction-changing Unicode is shown first, with hidden characters spelled out. Paste without
  hidden characters, paste exactly as is, or cancel.
- ⌘K clears the scrollback from memory (and the screen, when at a shell prompt).
- Root warning: a tab's number turns red while its foreground program runs as root.
- Configurable show/hide shortcut in Preferences (must include ⌃, ⌥ or ⌘; Reset restores ⌃`).
- Text size: ⌘+ / ⌘− / ⌘0 and a Preferences stepper (9–36 pt).
- Open Rabbit at login (Apple's built-in login item service, no helper installed).
- Find in scrollback: ⌘F, ⌘G, ⌘⇧G.
- App icon: a leaping rabbit in phosphor green on black. It is the menu bar icon (a vector
  template, so it follows light and dark menu bars), the app icon, and the header of the
  Preferences window. The art is traced to vectors by `scripts/make-icons.sh`.
- About Rabbit, in the menu bar menu.

### Security
- Paste protection defends against "pastejacking" (hidden or disguised clipboard content).
- The root warning comes from the kernel's process table, so output can't fake or hide it.
- A custom hotkey must use ⌃, ⌥ or ⌘ so it can never capture ordinary typing; the recorder only
  listens to Rabbit's own window while recording.

### Changed
- Preferences lists all shortcuts, including the current hotkey.
- Much shorter intro: just "Follow the white rabbit.", typed quickly and cleared after about
  2 seconds. Played once per new drop-down (new tabs skip it).

## [0.4.1] - 2026-11-26

### Added
- Preferences lists the keyboard shortcuts: show/hide (⌃`), new and close tab (⌘T / ⌘W),
  next and previous tab (⌘⇧] / ⌘⇧[), go to tab (⌘1–⌘9) and hide the focused drop-down (⌘H).

### Changed
- The Preferences window sizes itself to fit its contents.

## [0.4.0] - 2026-11-26

### Added
- Multiple monitors: each display gets its own drop-down with its own tabs and shells. ⌃`
  toggles the drop-down on the display under the mouse, so several can be open at once.
- Unplugging a monitor hides its drop-down without ending its shells; they return when the
  monitor reconnects. The menu bar menu shows them and can end them.

### Security
- Secure Keyboard Entry now tracks focus across all drop-downs: it stays on when moving between
  them and turns off only when focus leaves Rabbit.
- Shells waiting on a disconnected display are always listed in the menu bar menu, so nothing
  keeps running unnoticed.

### Changed
- "Hide when Rabbit loses focus" now means switching to another app; moving between Rabbit's
  own drop-downs no longer hides them.
- ⌘H hides only the focused drop-down.

### Fixed
- Preferences: the notes at the bottom wrap inside the window instead of running past its edge.

## [0.3.0] - 2026-11-26

### Added
- Tabs, Guake-style: ⌘T new tab, ⌘W close tab, ⌘⇧] / ⌘⇧[ next / previous, ⌘1–⌘9 to jump.
  Up to 9 tabs. The tab bar only appears once there's more than one tab.
- ⌘W asks before closing a tab that's still running something (ssh, vim, a long command).

### Security
- Tabs are numbered only; programs can't set tab titles.
- Closing a tab sends its shell SIGHUP and force-kills it after 2 seconds if needed, so no
  shell is left running in the background.

### Changed
- Typing `exit` now closes that tab. Closing the last tab opens a fresh shell.

## [0.2.0] - 2026-11-26

### Security
- Disabled SwiftTerm features Rabbit doesn't need: Kitty graphics, sixel and iTerm2 capability
  reports, OSC 8 hyperlinks, DECRQCRA screen read-back and the Kitty clipboard protocol.
- Capped escape-sequence payloads at 64 KB (SwiftTerm's default is 65 MB).
- Secure Keyboard Entry is now always on while Rabbit has focus (no longer a setting).
- Programs can no longer write to the clipboard via OSC 52 (reads were already blocked);
  the setting that allowed it is gone.
- Window restoration ("Resume") is disabled, so no window state or snapshot is saved to disk.
- SwiftTerm is pinned to exactly 1.99.4.

### Added
- Version, build number and source revision are stamped into the app at build time from git
  tags, and shown in Preferences and the menu bar menu.
- `scripts/release.sh` to cut releases, `scripts/build-pkg.sh` for an installer package.

### Changed
- README rewritten around the security-first design, with a full security model and known limits.

## [0.1.0] - 2026-11-26

### Added
- First version: Guake-style drop-down terminal on ⌃`, menu bar app, phosphor-green theme,
  "Wake up, Neo" intro, adjustable background opacity and drop-down height, Hardened Runtime.
