//! Watching keys, and pasting text, on Windows and on Linux with X11. Wayland has its own version in wayland.rs.

use std::path::PathBuf;
use std::sync::mpsc::{self, Sender};
use std::thread;
use std::time::Duration;

use arboard::{Clipboard, ImageData};
use enigo::{Direction, Enigo, Keyboard, Settings};

use crate::Result;
use crate::app::{Message, seconds};
use crate::hotkey::{Key, drop_repeats};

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
    let (sender, keys) = mpsc::channel();
    let passed_on = messages.clone();
    thread::spawn(move || {
        let pass_on = |(key, down, at)| {
            let _ = passed_on.send(Message::Key { key, down, at });
        };
        if cfg!(windows) { keys.into_iter().for_each(pass_on) } else { drop_repeats(&keys, pass_on) }
    });
    thread::spawn(move || {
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
            let _ = sender.send((key, down, seconds()));
        });
        if let Err(error) = result {
            let _ = messages.send(Message::Fatal(format!("cannot watch the keyboard: {error:?}")));
        }
    });
}

enum Saved {
    Files(Vec<PathBuf>),
    Text(String),
    Image(ImageData<'static>),
    Nothing,
}

pub struct DesktopPaster {
    clipboard: Clipboard,
    keys: Enigo,
    saved: Option<Saved>,
    /// What was selected, which Linux pastes on a middle click.
    #[cfg(target_os = "linux")]
    selected: Option<Option<String>>,
    ours: String,
}

impl DesktopPaster {
    pub fn new() -> Result<DesktopPaster> {
        let keys = Enigo::new(&Settings::default())?;
        Ok(DesktopPaster {
            clipboard: Clipboard::new()?,
            keys,
            saved: None,
            #[cfg(target_os = "linux")]
            selected: None,
            ours: String::new(),
        })
    }

    fn holds_our_text(&mut self) -> bool {
        self.clipboard.get_text().is_ok_and(|text| text == self.ours)
    }

    #[cfg(target_os = "linux")]
    fn selection(&mut self) -> Option<String> {
        use arboard::{GetExtLinux, LinuxClipboardKind};
        self.clipboard.get().clipboard(LinuxClipboardKind::Primary).text().ok()
    }

    fn snapshot(&mut self) -> Saved {
        // Files first, because many file managers offer their names as text too.
        if let Some(files) = self.clipboard.get().file_list().ok().filter(|files| !files.is_empty()) {
            Saved::Files(files)
        } else if let Ok(text) = self.clipboard.get_text() {
            Saved::Text(text)
        } else if let Ok(image) = self.clipboard.get_image() {
            Saved::Image(image)
        } else {
            Saved::Nothing
        }
    }

    /// On Windows, out of the Win+V history and the cloud clipboard: dictations do not belong there, and what is given
    /// back was either put there when it was copied, or is a password that must not be. Arboard cannot do it for images.
    fn set(&mut self) -> arboard::Set<'_> {
        #[cfg(windows)]
        {
            use arboard::SetExtWindows;
            self.clipboard.set().exclude_from_history().exclude_from_cloud()
        }
        #[cfg(not(windows))]
        self.clipboard.set()
    }

    fn put(&mut self, text: &str) -> Result<()> {
        self.set().text(text)?;
        #[cfg(target_os = "linux")]
        {
            use arboard::{LinuxClipboardKind, SetExtLinux};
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
        #[cfg(target_os = "linux")]
        {
            let selection = self.selection();
            if self.selected.is_none() || selection.as_ref() != Some(&self.ours) {
                self.selected = Some(selection);
            }
        }
        self.put(text)?;
        self.ours = text.to_string();
        thread::sleep(Duration::from_millis(30));

        // Linux terminals do not paste on Ctrl+V, but nearly everything there pastes on Shift+Insert.
        let (modifier, key) = if cfg!(windows) {
            // The V key by its number, because layouts such as Russian have no letter "v" to look up.
            (enigo::Key::Control, enigo::Key::Other(0x56))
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
        #[cfg(target_os = "linux")]
        if let Some(text) = self.selected.take().flatten() {
            use arboard::{LinuxClipboardKind, SetExtLinux};
            if self.selection().as_ref() == Some(&self.ours) {
                let _ = self.clipboard.set().clipboard(LinuxClipboardKind::Primary).text(text);
            }
        }
        if !self.holds_our_text() {
            return;
        }
        let _ = match saved {
            // Emptied first, because on Windows the dictated text would stay next to the files.
            Saved::Files(files) => self.clipboard.clear().and_then(|()| self.set().file_list(&files)),
            Saved::Text(text) => self.set().text(text),
            Saved::Image(image) => self.set().image(image),
            // Empty, or something that cannot be read back here. Leaving the dictated text is better than an empty clipboard.
            Saved::Nothing => Ok(()),
        };
    }
}
