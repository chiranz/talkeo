# Development

| | |
|---|---|
| `Sources/`, `Tests/` | Mac app, in Swift. `scripts/build.sh` builds it, `swift test` tests it |
| `desktop/` | Windows and Linux app, in Rust. `cargo test --release` in that folder |
| `Tests/end-to-end/` | Holds the key, speaks into a virtual microphone and checks the pasted text, on Windows and Linux (X11). GitHub runs it on every push |
| `setup.sh`, `setup.ps1` | Setup for each system |
| `scripts/tinyasr-commit.txt` | The exact TinyASR version that setup downloads |
| `Vendor/` | Downloaded engine and model, not in git |

Both apps use the same engine and model, and the same rules for the key and the dictionary. A change to `Hotkey.swift` or `WordList.swift` usually belongs in `hotkey.rs` or `words.rs` too.
