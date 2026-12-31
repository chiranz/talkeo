#!/bin/bash
# Sets up TinyFlow on macOS or Linux: installs what is missing (after asking), downloads the speech model, builds,
# and adds TinyFlow to your apps.
#   ./setup.sh          ask before installing anything
#   ./setup.sh --yes    install without asking
set -euo pipefail
cd "$(dirname "$0")"
. scripts/common.sh

YES=false
case "${1:-}" in
  "") ;;
  --yes) YES=true ;;
  *) echo "usage: ./setup.sh [--yes]"; exit 1 ;;
esac

stop() { echo "setup: $*" >&2; exit 1; }
confirm() {
  echo "$1"
  $YES && return
  local answer
  read -r -p "Continue? [y/N] " answer || stop "no answer; use ./setup.sh --yes to run without questions"
  [[ "$answer" == [yY]* ]] || stop "stopped; nothing was changed by this step"
}
as_root() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi; }

ensure_rust() {
  [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
  if rust_is_new_enough cargo || rust_is_new_enough cargo +nightly; then return; fi
  if command -v rustup >/dev/null; then
    confirm "Rust 1.$RUST_MINOR or newer is needed. This runs: rustup update stable, and makes stable the default."
    rustup update stable
    rustup default stable
  else
    confirm "Rust is needed to build TinyFlow. This runs the official installer from https://rustup.rs"
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
    . "$HOME/.cargo/env"
  fi
  rust_is_new_enough cargo || stop "Rust is still older than 1.$RUST_MINOR. If your system's package manager installed it, remove that one and run setup again"
}

setup_mac() {
  [ "$(uname -m)" = arm64 ] || stop "the Mac app needs Apple Silicon (M1 or newer)"
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || stop "the Mac app needs macOS 14 or later"
  xcode-select -p >/dev/null 2>&1 || stop "Apple's command line tools are missing. Run: xcode-select --install   then run setup again"
  ensure_rust
  scripts/build.sh
  local folder=/Applications
  [ -w "$folder" ] || folder=~/Applications # not an administrator
  local app=$folder/TinyFlow.app
  if [ -e "$app" ] && [ "$(defaults read "$app/Contents/Info.plist" CFBundleIdentifier 2>/dev/null)" != local.tinyflow ]; then
    stop "$app is a different app. Move it away, then run setup again"
  fi
  mkdir -p "$folder"
  # The old one goes last, so that there is always one that works.
  local old
  old=$(mktemp -d "$folder/.tinyflow-old.XXXXXX")
  if [ -e "$app" ]; then mv "$app" "$old/"; fi
  # Moved, not copied, so that Spotlight finds only one.
  if ! mv build/TinyFlow.app "$app"; then
    if [ -e "$old/TinyFlow.app" ]; then rm -rf "$app"; mv "$old/TinyFlow.app" "$app"; fi
    rm -rf "$old"
    stop "could not put TinyFlow in $folder"
  fi
  rm -rf "$old"
  # macOS would notice by itself, but later, and could show an old icon until then.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" || true
  echo
  if pgrep -xq TinyFlow; then echo "TinyFlow is still running the old version: quit it from its menu bar icon first."; fi
  echo "Ready. TinyFlow is in $folder. Open it from Spotlight, or with:  open '$app'"
}

install_linux_packages() {
  local missing=() packages=() install
  command -v git >/dev/null || missing+=(git)
  command -v curl >/dev/null || missing+=(curl)
  command -v cc >/dev/null || missing+=(cc)
  command -v pkg-config >/dev/null || missing+=(pkg-config)
  for library in alsa x11 xtst xi; do pkg-config --exists "$library" 2>/dev/null || missing+=("$library"); done
  if $WAYLAND && ! command -v wl-copy >/dev/null; then missing+=(wl-clipboard); fi
  [ ${#missing[@]} -gt 0 ] || return 0

  if command -v apt-get >/dev/null; then
    install=(apt-get install -y); packages=(git curl ca-certificates build-essential pkg-config libasound2-dev libx11-dev libxtst-dev libxi-dev)
  elif command -v dnf >/dev/null; then
    install=(dnf install -y); packages=(git curl gcc pkgconf-pkg-config alsa-lib-devel libX11-devel libXtst-devel libXi-devel)
  elif command -v pacman >/dev/null; then
    install=(pacman -S --needed --noconfirm); packages=(git curl gcc pkgconf alsa-lib libx11 libxtst libxi)
  elif command -v zypper >/dev/null; then
    install=(zypper --non-interactive install); packages=(git curl gcc pkgconf-pkg-config alsa-devel libX11-devel libXtst-devel libXi-devel)
  else
    stop "please install these with your package manager, then run setup again: ${missing[*]}"
  fi
  $WAYLAND && packages+=(wl-clipboard)
  confirm "Missing: ${missing[*]}. This runs as root: ${install[*]} ${packages[*]}"
  if [ "${install[0]}" = apt-get ]; then as_root apt-get update -q; fi
  as_root "${install[@]}" "${packages[@]}"
}

# Wayland hides keys from other apps, so TinyFlow reads the keyboard, and presses "paste", through the kernel.
allow_wayland_keys() {
  local rule=/etc/udev/rules.d/70-tinyflow.rules user
  user=$(id -un)
  if [ -e "$rule" ] && id -nG "$user" | grep -qw input; then
    # Without a name, id tells what this session may do, which changes only at the next login.
    id -nG | grep -qw input || RELOGIN=true
    return
  fi
  confirm "
You are using Wayland, where TinyFlow needs permission to read the keyboard and to press the paste keys.
This runs as root:
  - adds $user to the group \"input\"
  - lets that group create a virtual keyboard ($rule)
Be aware: every program you run could then read what you type, as is always the case on X11.
To undo it later: sudo gpasswd -d $user input; sudo rm $rule /etc/modules-load.d/tinyflow.conf"
  as_root usermod -aG input "$user"
  echo uinput | as_root tee /etc/modules-load.d/tinyflow.conf >/dev/null
  echo 'KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"' | as_root tee "$rule" >/dev/null
  as_root modprobe uinput || true
  as_root udevadm control --reload || true
  as_root udevadm trigger --name-match=uinput || true
  RELOGIN=true
}

setup_linux() {
  WAYLAND=false; RELOGIN=false
  if [ -n "${WAYLAND_DISPLAY:-}" ] || [ "${XDG_SESSION_TYPE:-}" = wayland ]; then WAYLAND=true; fi
  install_linux_packages
  ensure_rust
  fetch_tinyasr
  # The folder is named, because the user's cargo settings can point elsewhere.
  run_cargo build --release --locked --manifest-path desktop/Cargo.toml --target-dir desktop/target
  local data=${XDG_DATA_HOME:-$HOME/.local/share}
  local app=$data/tinyflow
  mkdir -p "$app/models" "$data/applications" ~/.local/bin
  # Replaced rather than overwritten, which fails while TinyFlow is running.
  rm -f "$app/tinyflow"
  cp desktop/target/release/tinyflow "$app/"
  cp Vendor/Models/* "$app/models/"
  cp Vendor/TinyASR-LICENSE "$app/"
  ln -sf "$app/tinyflow" ~/.local/bin/tinyflow
  cat > "$data/applications/tinyflow.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=TinyFlow
Comment=Voice typing: hold a key, talk, let go
Exec="$app/tinyflow" --window
Icon=audio-input-microphone
Terminal=true
Categories=Utility;
EOF
  if $WAYLAND; then allow_wayland_keys; fi
  echo
  if $RELOGIN; then echo "Log out and in again first, so that the new permission counts."; fi
  if pgrep -x tinyflow >/dev/null; then echo "TinyFlow is still running the old version: close it first."; fi
  echo "Ready. Open TinyFlow from your apps, or with:  ~/.local/bin/tinyflow"
}

case "$(uname -s)" in
  Darwin) setup_mac ;;
  Linux) setup_linux ;;
  *) stop "on Windows, run setup.ps1 in PowerShell instead" ;;
esac
