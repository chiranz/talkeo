//! Watching keys, and pasting text, on Windows and on Linux with X11. Wayland has its own version in wayland.rs.

use std::sync::mpsc::Sender;
use std::thread;
use std::time::Duration;

use arboard::{Clipboard, ImageData};
use enigo::{Direction, Enigo, Keyboard, Settings};

use crate::Result;
use crate::app::Message;
use crate::hotkey::Key;

/// Puts text where the cursor is.
pub trait Paster {
    fn paste(&mut self, text: &str) -> Result<()>;
    /// Gives back what was on the clipboard before, unless something else was copied since.
    fn restore(&mut self);
}

pub fn watch(key_name: &str, messages: Sender<Message>) {
    let dictation = match key_name {
        "f8" => rdev::Key::F8,
        "f9" => rdev::Key::F9,
        "scroll-lock" => rdev::Key::ScrollLock,
        _ => rdev::Key::ControlRight,
    };
    thread::spawn(move || {
        let sender = messages.clone();
        let result = rdev::listen(move |event| {
            let name = |key| match key {
                key if key == dictation => Key::Dictation,
                rdev::Key::Escape => Key::Escape,
                _ => Key::Other,
            };
            let (key, down) = match event.event_type {
                rdev::EventType::KeyPress(key) => (name(key), true),
                rdev::EventType::KeyRelease(key) => (name(key), false),
                rdev::EventType::ButtonPress(_) => (Key::MouseButton, true),
                _ => return,
            };
            let _ = sender.send(Message::key(key, down));
        });
        if let Err(error) = result {
            let _ = messages.send(Message::Fatal(format!("cannot watch the keyboard: {error:?}")));
        }
    });
}

enum Saved {
    Text(String),
    Image(ImageData<'static>),
    Nothing,
}

pub struct DesktopPaster {
    clipboard: Clipboard,
    keys: Enigo,
    saved: Option<Saved>,
    ours: String,
}

impl DesktopPaster {
    pub fn new() -> Result<DesktopPaster> {
        let keys = Enigo::new(&Settings::default())?;
        Ok(DesktopPaster { clipboard: Clipboard::new()?, keys, saved: None, ours: String::new() })
    }

    fn holds_our_text(&mut self) -> bool {
        self.clipboard.get_text().is_ok_and(|text| text == self.ours)
    }

    fn snapshot(&mut self) -> Saved {
        if let Ok(text) = self.clipboard.get_text() {
            Saved::Text(text)
        } else if let Ok(image) = self.clipboard.get_image() {
            Saved::Image(image)
        } else {
            Saved::Nothing
        }
    }

    fn put(&mut self, text: &str) -> Result<()> {
        #[cfg(windows)]
        {
            use arboard::SetExtWindows;
            // Keeps dictations out of the Win+V history and the cloud clipboard.
            self.clipboard.set().exclude_from_history().exclude_from_cloud().text(text)?;
        }
        #[cfg(target_os = "linux")]
        {
            use arboard::{LinuxClipboardKind, SetExtLinux};
            self.clipboard.set().text(text)?;
            // Shift+Insert reads this second clipboard in many terminals.
            self.clipboard.set().clipboard(LinuxClipboardKind::Primary).text(text)?;
        }
        Ok(())
    }
}

impl Paster for DesktopPaster {
    fn paste(&mut self, text: &str) -> Result<()> {
        // If our previous text is still there, the original is already saved: keep that one.
        if self.saved.is_none() || !self.holds_our_text() {
            self.saved = Some(self.snapshot());
        }
        self.put(text)?;
        self.ours = text.to_string();
        thread::sleep(Duration::from_millis(30));

        // Linux terminals do not paste on Ctrl+V, but nearly everything there pastes on Shift+Insert.
        let (modifier, key) = if cfg!(windows) {
            (enigo::Key::Control, enigo::Key::Unicode('v'))
        } else {
            (enigo::Key::Shift, enigo::Key::Insert)
        };
        self.keys.key(modifier, Direction::Press)?;
        let pressed = self.keys.key(key, Direction::Click);
        self.keys.key(modifier, Direction::Release)?;
        Ok(pressed?)
    }

    fn restore(&mut self) {
        let Some(saved) = self.saved.take() else { return };
        if !self.holds_our_text() {
            return;
        }
        let _ = match saved {
            Saved::Text(text) => self.clipboard.set_text(text),
            Saved::Image(image) => self.clipboard.set_image(image),
            // Perhaps files, which cannot be read back here. Leaving the dictated text is better than an empty clipboard.
            Saved::Nothing => Ok(()),
        };
    }
}
