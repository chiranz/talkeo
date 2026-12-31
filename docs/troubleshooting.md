# If something is wrong

**Mac: the key does nothing.** In System Settings > Privacy & Security > System & App Protection Override, the line under Talkeo must say "Control your entire Mac and all apps". If it does not, remove Talkeo from the list and add it again as described in the [README](../README.md#mac). If it does, quit and reopen Talkeo: macOS can keep giving a running app the old answer.

**Mac: the key stopped working after a rebuild.** Without a signing certificate macOS treats each build as a new app: Accessibility looks switched on but does nothing. Remove Talkeo from the list and add it again. To fix it for good, create a certificate once: Keychain Access > Certificate Assistant > Create a Certificate, name `Talkeo Local`, type Code Signing. The build picks it up.

**Windows: nothing happens in one particular app.** Windows keeps normal programs away from apps that run as administrator. Run Talkeo as administrator too if you need it there.

**"No sound from the microphone".** Check that the right input is chosen in the system's sound settings and is not muted. On Windows, also check Settings > Privacy & security > Microphone > Let desktop apps access your microphone.

**Linux: why setup asks about the `input` group.** Wayland does not let apps see each other's keys, so Talkeo reads the keyboard through this group. Every program you run could then read what you type, as is always the case on X11. How to undo it is under [Remove Talkeo](#remove-talkeo).

**Password fields.** The Mac app does not type into them. The Windows and Linux version cannot tell, so do not dictate there.

## Where the Mac keeps your history

In `~/Library/Application Support/Talkeo/History`, one folder per day: `entries.jsonl` has one dictation per line, with the recordings next to it as `.m4a`. Only your account can open the files and Time Machine skips them, but they are not encrypted, so other programs you run could read them.

What you say into a password field is never kept. Some websites and apps do not mark their password fields as such, and Talkeo cannot recognise those.

## Use another key on Windows or Linux

Close Talkeo, then run this once. The choices are `right-ctrl`, `f8`, `f9` and `scroll-lock`, and Talkeo remembers yours.

- Windows, in PowerShell: `& "$env:LOCALAPPDATA\Programs\Talkeo\talkeo.exe" --key f8`
- Linux: `~/.local/bin/talkeo --key f8`

## Remove Talkeo

Quit it, then delete:

- Mac: Talkeo in Applications, and `~/Library/Application Support/Talkeo` if you kept a history. For the dictionary and settings, run `defaults delete local.talkeo`. Also remove Talkeo from the list in Privacy & Security.
- Windows: the folder `%LOCALAPPDATA%\Programs\Talkeo` and Talkeo in the Start menu. The dictionary and settings are in `%APPDATA%\talkeo`.
- Linux: `~/.local/share/talkeo`, `~/.local/share/applications/talkeo.desktop` and `~/.local/bin/talkeo`. The dictionary and settings are in `~/.config/talkeo`.
- Linux with Wayland: also take back the permission to read the keyboard, unless something else needs it: `sudo gpasswd -d $USER input; sudo rm /etc/udev/rules.d/70-talkeo.rules /etc/modules-load.d/talkeo.conf`

## Moving from TinyFlow

Talkeo used to be called TinyFlow. To the system it is a new app (on the Mac the bundle identifier went from `local.tinyflow` to `local.talkeo`), so setup neither replaces the old one nor takes over its settings, dictionary or history. Do not run both: they would react to the same key.

1. Quit TinyFlow. On the Mac, first switch off "Open at login" in its window if it was on.
2. Run setup from this version, but do not open Talkeo yet.
3. To keep your settings, move them:
   - Mac, dictionary and settings: `defaults export local.tinyflow - | defaults import local.talkeo -`
   - Mac, history if you kept one: `mv ~/Library/Application\ Support/TinyFlow ~/Library/Application\ Support/Talkeo`
   - Windows, in PowerShell: `Move-Item "$env:APPDATA\tinyflow" "$env:APPDATA\talkeo"`
   - Linux: `mv ~/.config/tinyflow ~/.config/talkeo`
4. Open Talkeo. On the Mac, allow the microphone and the key again as described in the [README](../README.md#mac): macOS ties both permissions to the app they were given to. If you want Talkeo to open at login, switch that on again.
5. Delete what is left of TinyFlow:
   - Mac: TinyFlow in Applications, `~/Library/Application Support/TinyFlow` if you did not move it (nothing deletes its old dictations after 30 days any more), the settings with `defaults delete local.tinyflow`, and TinyFlow in the list in Privacy & Security.
   - Windows: the folder `%LOCALAPPDATA%\Programs\TinyFlow` and TinyFlow in the Start menu.
   - Linux: `~/.local/share/tinyflow`, `~/.local/share/applications/tinyflow.desktop` and `~/.local/bin/tinyflow`. With Wayland also `sudo rm /etc/udev/rules.d/70-tinyflow.rules /etc/modules-load.d/tinyflow.conf`; Talkeo has its own.

If you made a `TinyFlow Local` signing certificate, create one named `Talkeo Local` too: the build only looks for that name. If you set `TINYFLOW_MODELS`, it is now `TALKEO_MODELS`.
