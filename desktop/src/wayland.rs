//! Watching keys and pasting on Wayland, which does not let apps see each other's keys. This goes through the kernel
//! instead, so the user must be in the `input` group and allowed to use /dev/uinput; setup.sh takes care of both.

use std::collections::HashSet;
use std::io::Write;
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::sync::mpsc::Sender;
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;

use evdev::uinput::VirtualDevice;
use evdev::{AttributeSet, Device, EventSummary, EventType, InputEvent, KeyCode};

use crate::Result;
use crate::app::Message;
use crate::hotkey::Key;
use crate::keyboard::Paster;

const OUR_KEYBOARD: &str = "TinyFlow virtual keyboard";
const NO_ACCESS: &str = "Wayland needs extra permission. Run ./setup.sh, then log out and in again";

pub fn is_running() -> bool {
    std::env::var_os("WAYLAND_DISPLAY").is_some()
}

pub fn watch(key_name: &str, messages: Sender<Message>) -> Result<()> {
    let dictation = match key_name {
        "f8" => KeyCode::KEY_F8,
        "f9" => KeyCode::KEY_F9,
        "scroll-lock" => KeyCode::KEY_SCROLLLOCK,
        _ => KeyCode::KEY_RIGHTCTRL,
    };
    let open = Arc::new(Mutex::new(HashSet::new()));
    if !watch_new_devices(dictation, &open, &messages) {
        return Err(format!("no keyboard can be read. {NO_ACCESS}").into());
    }
    // Keyboards can be plugged in later.
    thread::spawn(move || {
        loop {
            thread::sleep(Duration::from_secs(2));
            watch_new_devices(dictation, &open, &messages);
        }
    });
    Ok(())
}

/// Returns whether any keyboard was found.
fn watch_new_devices(dictation: KeyCode, open: &Arc<Mutex<HashSet<PathBuf>>>, messages: &Sender<Message>) -> bool {
    let mut found = false;
    for (path, device) in evdev::enumerate() {
        let has = |key| device.supported_keys().is_some_and(|keys| keys.contains(key));
        let is_keyboard = has(dictation) && device.name() != Some(OUR_KEYBOARD);
        found |= is_keyboard;
        if (is_keyboard || has(KeyCode::BTN_LEFT)) && open.lock().unwrap().insert(path.clone()) {
            let (open, messages) = (open.clone(), messages.clone());
            thread::spawn(move || {
                read(device, dictation, &messages);
                open.lock().unwrap().remove(&path);
            });
        }
    }
    found
}

/// Every kind of button and touch that is not on a keyboard.
const BUTTONS: std::ops::Range<u16> = 0x100..0x160;

/// Returns when the device is unplugged.
fn read(mut device: Device, dictation: KeyCode, messages: &Sender<Message>) {
    let mut is_held = false;
    while let Ok(events) = device.fetch_events() {
        for event in events {
            let EventSummary::Key(_, code, value) = event.destructure() else { continue };
            let key = match code {
                code if code == dictation => {
                    is_held = value != 0;
                    Key::Dictation
                }
                KeyCode::KEY_ESC => Key::Escape,
                // A finger on a touchpad arrives here too, and must not count as typing.
                code if BUTTONS.contains(&code.code()) => Key::MouseButton,
                _ => Key::Other,
            };
            let _ = messages.send(Message::key(key, value != 0));
        }
    }
    if is_held {
        let _ = messages.send(Message::key(Key::Dictation, false));
    }
}

pub struct WaylandPaster {
    keyboard: VirtualDevice,
    saved: Option<Option<Copied>>,
    /// What was selected, which is pasted on a middle click.
    selected: Option<Option<Copied>>,
    ours: String,
}

/// Something on the clipboard, in one of the forms it was offered in.
struct Copied {
    kind: String,
    data: Vec<u8>,
}

impl WaylandPaster {
    pub fn new() -> Result<WaylandPaster> {
        let keys = AttributeSet::from_iter([KeyCode::KEY_LEFTSHIFT, KeyCode::KEY_INSERT]);
        let keyboard = VirtualDevice::builder()
            .and_then(|builder| builder.name(OUR_KEYBOARD).with_keys(&keys)?.build())
            .map_err(|error| format!("cannot create a virtual keyboard ({error}). {NO_ACCESS}"))?;
        // Fails here, not at the first dictation, if wl-clipboard is missing.
        Command::new("wl-copy").arg("--version").output().map_err(|_| "wl-clipboard is not installed. Run ./setup.sh")?;
        Ok(WaylandPaster { keyboard, saved: None, selected: None, ours: String::new() })
    }

    fn press(&mut self, key: KeyCode, down: bool) -> Result<()> {
        self.keyboard.emit(&[InputEvent::new(EventType::KEY.0, key.code(), i32::from(down))])?;
        thread::sleep(Duration::from_millis(8));
        Ok(())
    }
}

fn wl_paste(arguments: &[&str], primary: bool) -> Option<Vec<u8>> {
    let mut command = Command::new("wl-paste");
    command.args(arguments).stderr(Stdio::null());
    if primary {
        command.arg("--primary");
    }
    let output = command.output().ok()?;
    output.status.success().then_some(output.stdout)
}

/// Whether the clipboard still has the text we put there.
fn holds(text: &str, primary: bool) -> bool {
    wl_paste(&["--no-newline", "--type", "text"], primary).is_some_and(|data| data == text.as_bytes())
}

/// What is on the clipboard, or None if it is empty.
fn copied(primary: bool) -> Option<Copied> {
    let kinds = String::from_utf8(wl_paste(&["--list-types"], primary)?).ok()?;
    let kind = best_kind(&kinds)?;
    // Without --no-newline, wl-paste would add one to text.
    let data = wl_paste(&["--no-newline", "--type", kind], primary)?;
    Some(Copied { kind: kind.to_string(), data })
}

/// Only one form can be given back. Files are often offered as text too, and images as a bit of web page.
fn best_kind(kinds: &str) -> Option<&str> {
    let find = |wanted: &str| kinds.lines().find(|kind| kind.starts_with(wanted));
    find("text/uri-list")
        .or_else(|| find("text/plain;charset=utf-8"))
        .or_else(|| find("text/plain"))
        .or_else(|| find("image/png"))
        .or_else(|| find("image/"))
        .or_else(|| kinds.lines().next())
}

fn set_clipboard(kind: &str, data: &[u8], primary: bool) -> Result<()> {
    let mut command = Command::new("wl-copy");
    command.args(["--type", kind]);
    if primary {
        command.arg("--primary");
    }
    // Its background process keeps these open, so it must not inherit ours.
    let mut child = command.stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::null()).spawn()?;
    child.stdin.take().ok_or("wl-copy has no input")?.write_all(data)?;
    if child.wait()?.success() { Ok(()) } else { Err("wl-copy could not set the clipboard".into()) }
}

impl Paster for WaylandPaster {
    fn paste(&mut self, text: &str) -> Result<()> {
        // If our previous text is still there, the original is already saved: keep that one.
        if self.saved.is_none() || !holds(&self.ours, false) {
            self.saved = Some(copied(false));
        }
        if self.selected.is_none() || !holds(&self.ours, true) {
            self.selected = Some(copied(true));
        }
        set_clipboard("text/plain", text.as_bytes(), false)?;
        // Shift+Insert reads this second clipboard in many terminals. Not every desktop has it.
        let _ = set_clipboard("text/plain", text.as_bytes(), true);
        self.ours = text.to_string();
        thread::sleep(Duration::from_millis(30));

        self.press(KeyCode::KEY_LEFTSHIFT, true)?;
        self.press(KeyCode::KEY_INSERT, true)?;
        self.press(KeyCode::KEY_INSERT, false)?;
        self.press(KeyCode::KEY_LEFTSHIFT, false)
    }

    fn restore(&mut self) {
        for (before, primary) in [(self.saved.take().flatten(), false), (self.selected.take().flatten(), true)] {
            let Some(Copied { kind, data }) = before else { continue };
            if holds(&self.ours, primary) {
                let _ = set_clipboard(&kind, &data, primary);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_most_useful_form_is_kept() {
        assert_eq!(best_kind("text/plain\ntext/uri-list\n"), Some("text/uri-list"));
        assert_eq!(best_kind("text/html\nimage/png\n"), Some("image/png"));
        assert_eq!(best_kind("text/html\ntext/plain\ntext/plain;charset=utf-8\n"), Some("text/plain;charset=utf-8"));
        assert_eq!(best_kind("application/x-thing\n"), Some("application/x-thing"));
        assert_eq!(best_kind(""), None);
    }
}
