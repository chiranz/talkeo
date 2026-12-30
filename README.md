# TinyFlow

Voice typing for macOS, Windows and Linux. Hold a key, talk, let go, and the text appears where your cursor is.

Everything runs on your computer. Speech is recognised by [TinyASR](https://github.com/dkaraush/tinyasr), a 35 MB model; no audio is saved or sent. The internet is only needed once, for setup.

It writes down English speech as English text. It does not translate.

## Install

You need [git](https://git-scm.com/downloads). Setup downloads the speech model, builds TinyFlow, and asks before it installs anything else that is missing.

### macOS

Apple Silicon (M1 or newer), macOS 14 or later.

```sh
git clone <this repository> tiny-flow && cd tiny-flow
./setup.sh
open build/TinyFlow.app
```

TinyFlow then asks for two permissions: Microphone, and Accessibility to see the key and paste the text.

### Windows

Windows 10 or 11, in PowerShell:

```powershell
git clone <this repository> tiny-flow; cd tiny-flow
powershell -ExecutionPolicy Bypass -File setup.ps1
build\tinyflow\tinyflow.exe
```

If they are missing, setup offers to install Rust and Microsoft's C++ build tools (a few GB).

### Linux

X11 or Wayland, with apt, dnf, pacman or zypper. On other systems setup lists what to install.

```sh
git clone <this repository> tiny-flow && cd tiny-flow
./setup.sh
build/tinyflow/tinyflow
```

Wayland does not let apps see each other's keys, so there setup asks to add you to the `input` group; log out and in once afterwards. Every program you run could then read what you type, as is always the case on X11. Setup shows how to undo it.

## Use

| | macOS | Windows and Linux |
|---|---|---|
| Talk, release to insert | Hold Fn | Hold Right Ctrl |
| Hands-free, press again to insert | Double-tap, or key + Space | Double-tap |
| Cancel | Esc | Esc |
| Paste the last dictation again | Ctrl + Cmd + V | – |
| Change the key | TinyFlow window | `tinyflow --key f8` (or `f9`, `scroll-lock`, `right-ctrl`) |
| Status | Floating bar and menu bar | The terminal it runs in |

To turn a recording into text on Windows or Linux: `tinyflow transcribe recording.wav`

### Your own words

The dictionary has one entry per line. A plain line is a word to listen for, and `heard => wanted` replaces one with the other:

```
TypeScript
next js => Next.js
```

On the Mac it is in the TinyFlow window. Elsewhere it is a file, and changes count from the next dictation:

- Windows: `%APPDATA%\tinyflow\dictionary.txt`
- Linux: `~/.config/tinyflow/dictionary.txt`

## If something is wrong

**Mac: which button to click for Accessibility.** On macOS 27.3 and later the dialog offers "Choose Apps" and "Override System Protections". TinyFlow needs the second one, because it has to notice the key and paste in whichever app you are using. That is a broad permission: it lets an app read everything you type and control the whole Mac. TinyFlow uses it for the key, for the paste, and to look at the text field you are in. You can take it back in System Settings > Privacy & Security > System & App Protection Override.

**Mac: the key does nothing.** If you clicked "Choose Apps", remove TinyFlow from that list, add it again and click "Override System Protections". If you did choose that, quit and reopen TinyFlow: macOS can keep giving a running app the old answer.

**Mac: the key stopped working after a rebuild.** Without a signing certificate macOS treats each build as a new app: Accessibility looks switched on but does nothing. Remove TinyFlow from the list and add it again. To fix it for good, create a certificate once: Keychain Access > Certificate Assistant > Create a Certificate, name `TinyFlow Local`, type Code Signing. The build picks it up.

**Windows: nothing happens in one particular app.** Windows keeps normal programs away from apps that run as administrator. Run TinyFlow as administrator too if you need it there.

**"No sound from the microphone".** Check that the right input is chosen in the system's sound settings and is not muted. On Windows, also check Settings > Privacy & security > Microphone > Let desktop apps access your microphone.

**Password fields.** The Mac app does not type into them. The Windows and Linux version cannot tell, so do not dictate there.

## Development

| | |
|---|---|
| `Sources/`, `Tests/` | Mac app, in Swift. `scripts/build.sh` builds it, `swift test` tests it |
| `desktop/` | Windows and Linux app, in Rust. `cargo test --release` in that folder |
| `setup.sh`, `setup.ps1` | Setup for each system |
| `scripts/tinyasr-commit.txt` | The exact TinyASR version that setup downloads |
| `Vendor/` | Downloaded engine and model, not in git |

Both apps use the same engine and model, and the same rules for the key and the dictionary. A change to `Hotkey.swift` or `WordList.swift` usually belongs in `hotkey.rs` or `words.rs` too.

## License

TinyFlow is under the [MIT license](LICENSE). The speech engine, TinyASR, is under the Apache 2.0 license; setup puts a copy next to the app.
