# If something is wrong

**Mac: the key does nothing.** In System Settings > Privacy & Security > System & App Protection Override, the line under TinyFlow must say "Control your entire Mac and all apps". If it does not, remove TinyFlow from the list and add it again as described in the [README](../README.md#mac). If it does, quit and reopen TinyFlow: macOS can keep giving a running app the old answer.

**Mac: the key stopped working after a rebuild.** Without a signing certificate macOS treats each build as a new app: Accessibility looks switched on but does nothing. Remove TinyFlow from the list and add it again. To fix it for good, create a certificate once: Keychain Access > Certificate Assistant > Create a Certificate, name `TinyFlow Local`, type Code Signing. The build picks it up.

**Windows: nothing happens in one particular app.** Windows keeps normal programs away from apps that run as administrator. Run TinyFlow as administrator too if you need it there.

**"No sound from the microphone".** Check that the right input is chosen in the system's sound settings and is not muted. On Windows, also check Settings > Privacy & security > Microphone > Let desktop apps access your microphone.

**Linux: why setup asks about the `input` group.** Wayland does not let apps see each other's keys, so TinyFlow reads the keyboard through this group. Every program you run could then read what you type, as is always the case on X11. Setup shows how to undo it.

**Password fields.** The Mac app does not type into them. The Windows and Linux version cannot tell, so do not dictate there.

## Use another key on Windows or Linux

Close TinyFlow, then run this once. The choices are `right-ctrl`, `f8`, `f9` and `scroll-lock`, and TinyFlow remembers yours.

- Windows, in PowerShell: `& "$env:LOCALAPPDATA\Programs\TinyFlow\tinyflow.exe" --key f8`
- Linux: `~/.local/bin/tinyflow --key f8`

## Remove TinyFlow

Quit it, then delete:

- Mac: TinyFlow in Applications.
- Windows: the folder `%LOCALAPPDATA%\Programs\TinyFlow` and TinyFlow in the Start menu.
- Linux: `~/.local/share/tinyflow`, `~/.local/share/applications/tinyflow.desktop` and `~/.local/bin/tinyflow`.
