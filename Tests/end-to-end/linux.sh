#!/bin/bash
# Holds the real key, plays speech into the default microphone, and checks what lands in a terminal.
# For test machines: run it under xvfb-run, with xdotool, xterm, xclip, desktop-file-utils and PulseAudio installed.
set -euo pipefail
cd "$(dirname "$0")/../.."
out=$(mktemp -d)
recording=Tests/TinyFlowCoreTests/Fixtures/dictation.wav
right_ctrl=105 # by number, because by name xdotool presses an extra key
unset WAYLAND_DISPLAY

finish() {
  local result=$?
  echo "--- typed:"; cat "$out/typed" || true
  echo "--- log:"; cat "$out/log" || true
  # shellcheck disable=SC2046
  kill $(jobs -p) 2>/dev/null || true
  exit $result
}
trap finish EXIT
wait_for() {
  local what=$1 tries=$(($2 * 10)); shift 2
  until "$@"; do
    ((tries-- > 0)) || { echo "timed out waiting for: $what"; exit 1; }
    sleep 0.1
  done
}
count_is() { [ "$(grep -o "$2" "$out/$1" 2>/dev/null | wc -l)" -eq "$3" ]; }

pactl load-module module-null-sink sink_name=cable >/dev/null
pactl set-default-sink cable
pactl set-default-source cable.monitor

touch "$out/typed"
xterm -e bash -c "stty -icanon -echo; exec cat > '$out/typed'" &
window=$(xdotool search --sync --onlyvisible --class xterm | head -1)
xdotool windowfocus --sync "$window"
entry=${XDG_DATA_HOME:-$HOME/.local/share}/applications/tinyflow.desktop
desktop-file-validate "$entry"
# The command behind the icon in the app menu.
eval "$(sed -n 's/^Exec=//p' "$entry")" >"$out/log" 2>&1 &
wait_for "TinyFlow to start" 30 count_is log "is running" 1
sleep 1
if second=$(~/.local/bin/tinyflow 2>&1) || [[ "$second" != *"already running"* ]]; then echo "a second copy started: $second"; exit 1; fi
printf 'old clipboard' | xclip -selection clipboard

for round in 1 2; do
  xdotool keydown $right_ctrl
  wait_for "recording to start" 10 count_is log listening "$round"
  paplay "$recording"
  xdotool keyup $right_ctrl
  wait_for "dictation $round in the terminal" 30 count_is typed "pull request" "$round"
done
sleep 2
[ "$(xclip -selection clipboard -o)" = "old clipboard" ] || { echo "the clipboard was not given back"; exit 1; }

before=$(cat "$out/typed")
xdotool keydown $right_ctrl
wait_for "the third recording to start" 10 count_is log listening 3
# With speech, or nothing would be typed even if Esc did not work.
paplay "$recording"
xdotool key Escape
sleep 0.5
xdotool keyup $right_ctrl
sleep 3
# The terminal itself receives the Esc key.
[ "$(tr -d '\033' < "$out/typed")" = "$before" ] || { echo "Esc did not cancel"; exit 1; }
echo "PASS: two dictations pasted, clipboard given back, Esc cancels"
