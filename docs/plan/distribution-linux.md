# Linux distribution

[← Roadmap](../../ROADMAP.md) · Milestone 7 · See also [Permissions and onboarding](permissions-onboarding.md#linux) and [Release CI](release-ci.md)

**Goal:** packages that work without `setup.sh`, and Wayland support without joining the `input` group. Call it a **beta** until people have used it on real desktops.

**Today** the app is built from source and runs in a terminal window. X11 works and is tested in CI. On Wayland it reads the keyboard through the `input` group. None of the plan below is built, and the portals need a prototype.

The app itself is the same as on [Windows](distribution-windows.md#structure): Rust `core/` and a Tauri `app/`.

## X11 and Wayland

| Part | X11 | Wayland |
|---|---|---|
| **Key** | Works now | GlobalShortcuts portal |
| **Pasting** | Shift+Insert, as now | RemoteDesktop portal |
| **Clipboard** | Built in | Keep `wl-copy`. Declare `wl-clipboard` as a dependency |
| **Floating bar** | Works | GNOME does not let apps [keep a window on top](https://discourse.gnome.org/t/any-way-to-set-window-always-on-top-programmatically/31579). Use the tray icon and sounds |
| **Fallback** | Copy only | Copy only, plus a command people can bind to a key |

## Wayland

Wayland deliberately keeps apps from watching keys or typing into other apps. Talkeo has to ask through system portals. **All of this is unverified for Talkeo.**

- **[GlobalShortcuts](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.GlobalShortcuts.html)** reports press and release, so holding a key can work. GNOME [48 or later](https://release.gnome.org/48/developers/), KDE and Hyprland offer it. Suggest F9 or a combination: some desktops refuse a single key such as Right Ctrl. The desktop has the last word, so show the key it assigned.
- **[RemoteDesktop](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.RemoteDesktop.html)** can press the paste keys. Ask for the keyboard only, with `persist_mode` 2. Each saved token works once, so store the new one every time. Pasting is less certain on Hyprland and Sway.
- **App ID.** Portals need a matching app ID and `.desktop` file. An app outside Flatpak registers through the [host registry](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.host.portal.Registry.html).
- **Check what is there when the app runs.** Do not guess from the name of the desktop.
- **If anything is missing or refused, copy the text.** Today `connect()` (`app.rs:157-168`) ends the app when access is missing (`wayland.rs:21-22`).

### The `input` group

Today `setup.sh:101-123` adds the user to the `input` group. Every program that person runs can then read the keyboard.

- Do not make this the normal route. Keep it as a manual option for desktops without portals, clearly labelled with that risk.
- Help existing users undo it once the portals work for them:
  `sudo gpasswd -d $USER input; sudo rm /etc/udev/rules.d/70-talkeo.rules /etc/modules-load.d/talkeo.conf`, then log out and in. Say first that other programs may rely on the group.
- **Never give the main program special privileges**: no root, no setuid, no added capabilities. It includes a web view, which makes that unsafe. If old desktops really need more, write a tiny separate helper and have it reviewed.

## Packages

| Package | For | Updates |
|---|---|---|
| `.deb` | Ubuntu, Debian, Mint | A notice in the app with a link |
| `.rpm` | Fedora, openSUSE | A notice in the app with a link |
| AppImage | Other systems | Updates itself |

- File names: `Talkeo-linux-x64.AppImage`, `.deb` and `.rpm`, and the same with `arm64`.
- Build on Debian 12. An app built on an older system also runs on newer ones, and Tauri [advises](https://v2.tauri.app/distribute/appimage/) the oldest base you support. Debian 12 is [supported until June 2028](https://wiki.debian.org/LTS). Ubuntu 22.04 is older, so it will probably not work there (**unverified**).
- Tauri needs WebKitGTK. Declare it, together with `wl-clipboard`, in the `.deb` and `.rpm`.
- There is no paid signing on Linux. Publish `SHA256SUMS` and [GitHub attestations](https://docs.github.com/en/actions/concepts/security/artifact-attestations).
- Tauri can also update a `.deb` or `.rpm`, but would ask for the administrator password. A notice is calmer.
- Do not write `apt install talkeo` on the website before a package repository exists.

## Flathub, later

Flathub reaches systems such as the Steam Deck and Fedora Silverblue. Wait until the portals work, because its sandbox blocks both `/dev/input` and `/dev/uinput`, which the app uses today on Wayland.

- On a desktop without portals, the Flatpak can only copy.
- It needs the microphone through PulseAudio.
- The in-app updater must be off.

The AUR and package repositories can follow when people ask.

## Test table

CI covers only X11. Fill this in by hand for each beta.

| Desktop | Graphics | Window appears | Key | Paste | Copy fallback |
|---|---|---|---|---|---|
| GNOME, Wayland | Intel or AMD | | | | |
| GNOME, Wayland | NVIDIA | | | | |
| KDE, Wayland | Intel or AMD | | | | |
| Hyprland or Sway | Any | | | | |
| Any, X11 | Any | | | | |

## Acceptance

- [ ] Each package installs, starts and uninstalls on a clean system
- [ ] On GNOME and KDE with Wayland, a user outside the `input` group can dictate and paste
- [ ] Refusing either portal leads to copy mode. The app never exits because of it
- [ ] After a restart, no question is asked again while the saved grant is valid
- [ ] The AppImage updates from version N to N+1
- [ ] No dictated text in any log or terminal
