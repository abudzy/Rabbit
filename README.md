<p align="center">
  <img src="Support/Art/rabbit-icon-256.png" width="128" height="128" alt="Rabbit icon: a leaping rabbit in phosphor green on black">
</p>

<h1 align="center">Rabbit</h1>

<p align="center">
  A drop-down terminal for macOS.
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#shortcuts">Shortcuts</a>
</p>

<br>

Press **⌘⎋** and a terminal slides down from the top of the screen. Press it again and it's gone.

One color on black. Two windows, four tabs each, always open. One drop-down per display. Nothing else.

## Highlights

**Always within reach.** It stays on top until you put it away, on every display.

**Private on calls.** Screen sharing, recordings and screenshots can't see it.

**Clean pastes.** Hidden characters are removed from everything you paste. Images and files
paste as paths.

**Nothing missed.** A tab you're not looking at pulses when something new shows up in it.

## Install

Requires macOS 14 or later.

1. Download **Rabbit-X.Y.Z.zip** from the [latest release](https://github.com/abudzy/Rabbit/releases/latest) and open it.
2. Drag **Rabbit.app** into your Applications folder.
3. Open it. Rabbit lives in the menu bar.

The first time, macOS may say it can't check Rabbit for malicious software. Open
**System Settings → Privacy & Security**, click **Open Anyway** next to Rabbit, and open it again.

<details>
<summary>Build from source</summary>

Needs Xcode and access to [SwiftTerm-Rabbit](https://github.com/abudzy/SwiftTerm-Rabbit), the
private copy of SwiftTerm that Rabbit is built on.

```bash
git clone https://github.com/abudzy/Rabbit.git
cd Rabbit
./Support/scripts/build-app.sh
cp -R build/Rabbit.app /Applications/
```
</details>

## Shortcuts

| | |
|---|---|
| Show or hide | **⌘⎋** |
| Next tab of the selected window | **⌘\`** |
| Tab 1–4 of the selected window | **⌘1–⌘4** |
| Open a second window, or close the selected one | **⌘W** |
| Switch to the other window | **⌘S** |
| Clear scrollback | **⌘E** |
| Find (then Return for the next match) | **⌘F** |

Every shortcut is ⌘ and one key, all under the left hand. Preferences are in the menu bar icon.
