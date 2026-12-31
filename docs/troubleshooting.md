# If something is wrong

**Mac: the key does nothing.** In System Settings > Privacy & Security > System & App Protection Override, the line under TinyFlow must say "Control your entire Mac and all apps". If it does not, remove TinyFlow from the list and add it again as described in the [README](../README.md#mac). If it does, quit and reopen TinyFlow: macOS can keep giving a running app the old answer.

**Mac: the key stopped working after a rebuild.** Without a signing certificate macOS treats each build as a new app: Accessibility looks switched on but does nothing. Remove TinyFlow from the list and add it again. To fix it for good, create a certificate once: Keychain Access > Certificate Assistant > Create a Certificate, name `TinyFlow Local`, type Code Signing. The build picks it up.

**Windows: nothing happens in one particular app.** Windows keeps normal programs away from apps that run as administrator. Run TinyFlow as administrator too if you need it there.

**"No sound from the microphone".** Check that the right input is chosen in the system's sound settings and is not muted. On Windows, also check Settings > Privacy & security > Microphone > Let desktop apps access your microphone.

**Linux: why setup asks about the `input` group.** Wayland does not let apps see each other's keys, so TinyFlow reads the keyboard through this group. Every program you run could then read what you type, as is always the case on X11. How to undo it is under [Remove TinyFlow](#remove-tinyflow).

**Password fields.** The Mac app does not type into them. The Windows and Linux version cannot tell, so do not dictate there.

## Where the Mac keeps your history

In `~/Library/Application Support/TinyFlow/History`, one folder per day: `entries.jsonl` has one dictation per line, with the recordings next to it as `.m4a`. Only your account can open the files and Time Machine skips them, but they are not encrypted, so other programs you run could read them.

What you say into a password field is never kept. Some websites and apps do not mark their password fields as such, and TinyFlow cannot recognise those.

## Use another key on Windows or Linux

Close TinyFlow, then run this once. The choices are `right-ctrl`, `f8`, `f9` and `scroll-lock`, and TinyFlow remembers yours.

- Windows, in PowerShell: `& "$env:LOCALAPPDATA\Programs\TinyFlow\tinyflow.exe" --key f8`
- Linux: `~/.local/bin/tinyflow --key f8`

## Remove TinyFlow

Quit it, then delete:

- Mac: TinyFlow in Applications, and `~/Library/Application Support/TinyFlow` if you kept a history. For the dictionary and settings, run `defaults delete local.tinyflow`. Also remove TinyFlow from the list in Privacy & Security.
- Windows: the folder `%LOCALAPPDATA%\Programs\TinyFlow` and TinyFlow in the Start menu. The dictionary and settings are in `%APPDATA%\tinyflow`.
- Linux: `~/.local/share/tinyflow`, `~/.local/share/applications/tinyflow.desktop` and `~/.local/bin/tinyflow`. The dictionary and settings are in `~/.config/tinyflow`.
- Linux with Wayland: also take back the permission to read the keyboard, unless something else needs it: `sudo gpasswd -d $USER input; sudo rm /etc/udev/rules.d/70-tinyflow.rules /etc/modules-load.d/tinyflow.conf`
