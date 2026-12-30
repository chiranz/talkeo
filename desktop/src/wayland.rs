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

/// Returns when the device is unplugged.
fn read(mut device: Device, dictation: KeyCode, messages: &Sender<Message>) {
    while let Ok(events) = device.fetch_events() {
        for event in events {
            let EventSummary::Key(_, code, value) = event.destructure() else { continue };
            let key = match code {
                code if code == dictation => Key::Dictation,
                KeyCode::KEY_ESC => Key::Escape,
                KeyCode::BTN_LEFT | KeyCode::BTN_RIGHT | KeyCode::BTN_MIDDLE => Key::MouseButton,
                _ => Key::Other,
            };
            let _ = messages.send(Message::key(key, value != 0));
        }
    }
}

pub struct WaylandPaster {
    keyboard: VirtualDevice,
    saved: Option<Option<String>>,
    ours: String,
}

impl WaylandPaster {
    pub fn new() -> Result<WaylandPaster> {
        let keys = AttributeSet::from_iter([KeyCode::KEY_LEFTSHIFT, KeyCode::KEY_INSERT]);
        let keyboard = VirtualDevice::builder()
            .and_then(|builder| builder.name(OUR_KEYBOARD).with_keys(&keys)?.build())
            .map_err(|error| format!("cannot create a virtual keyboard ({error}). {NO_ACCESS}"))?;
        // Fails here, not at the first dictation, if wl-clipboard is missing.
        Command::new("wl-copy").arg("--version").output().map_err(|_| "wl-clipboard is not installed. Run ./setup.sh")?;
        Ok(WaylandPaster { keyboard, saved: None, ours: String::new() })
    }

    fn press(&mut self, key: KeyCode, down: bool) -> Result<()> {
        self.keyboard.emit(&[InputEvent::new(EventType::KEY.0, key.code(), i32::from(down))])?;
        thread::sleep(Duration::from_millis(8));
        Ok(())
    }
}

/// The clipboard's text, or None if it is empty or holds something else.
fn clipboard_text() -> Option<String> {
    let output = Command::new("wl-paste").args(["--no-newline", "--type", "text"]).stderr(Stdio::null()).output().ok()?;
    output.status.success().then(|| String::from_utf8(output.stdout).ok())?
}

fn set_clipboard(text: &str, primary: bool) -> Result<()> {
    let mut command = Command::new("wl-copy");
    command.args(["--type", "text/plain"]);
    if primary {
        command.arg("--primary");
    }
    // Its background process keeps these open, so it must not inherit ours.
    let mut child = command.stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::null()).spawn()?;
    child.stdin.take().ok_or("wl-copy has no input")?.write_all(text.as_bytes())?;
    if child.wait()?.success() { Ok(()) } else { Err("wl-copy could not set the clipboard".into()) }
}

impl Paster for WaylandPaster {
    fn paste(&mut self, text: &str) -> Result<()> {
        let current = clipboard_text();
        // If our previous text is still there, the original is already saved: keep that one.
        if self.saved.is_none() || current.as_ref() != Some(&self.ours) {
            self.saved = Some(current);
        }
        set_clipboard(text, false)?;
        // Shift+Insert reads this second clipboard in many terminals. Not every desktop has it.
        let _ = set_clipboard(text, true);
        self.ours = text.to_string();
        thread::sleep(Duration::from_millis(30));

        self.press(KeyCode::KEY_LEFTSHIFT, true)?;
        self.press(KeyCode::KEY_INSERT, true)?;
        self.press(KeyCode::KEY_INSERT, false)?;
        self.press(KeyCode::KEY_LEFTSHIFT, false)
    }

    fn restore(&mut self) {
        let Some(Some(text)) = self.saved.take() else { return };
        if clipboard_text().as_ref() == Some(&self.ours) {
            let _ = set_clipboard(&text, false);
        }
    }
}
