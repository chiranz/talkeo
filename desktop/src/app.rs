//! Runs a dictation from key press to pasted text. Keys and audio arrive as messages from other threads.

use std::collections::VecDeque;
use std::sync::OnceLock;
use std::sync::mpsc::{self, Receiver, RecvTimeoutError, Sender};
use std::time::{Duration, Instant};

use tinyasr::Models;

use crate::hotkey::{Action, Key, Machine};
use crate::keyboard::{self, DesktopPaster, Paster};
use crate::microphone::Microphone;
use crate::speech::{self, Speech};
use crate::{Result, config};

pub enum Message {
    Key { key: Key, down: bool, at: f64 },
    Audio(u64, Vec<f32>),
    MicrophoneFailed(u64, String),
    Fatal(String),
}

impl Message {
    pub fn key(key: Key, down: bool) -> Message {
        static START: OnceLock<Instant> = OnceLock::new();
        Message::Key { key, down, at: START.get_or_init(Instant::now).elapsed().as_secs_f64() }
    }
}

/// People let go of the key slightly before the last word ends.
const TAIL: Duration = Duration::from_millis(150);
/// Slow apps read the clipboard late, so it is given back after a moment rather than at once.
const RESTORE_DELAY: Duration = Duration::from_secs(1);
/// Our own paste shows up as key presses. They arrive within this time.
const PASTE_ECHO: f64 = 0.15;
const MAXIMUM_LENGTH: Duration = Duration::from_secs(20 * 60);

struct Recording {
    id: u64,
    speech: Speech,
    started: Instant,
    microphone: Option<Microphone>,
}

struct App {
    models: &'static Models,
    sender: Sender<Message>,
    messages: Receiver<Message>,
    /// Keys pressed while a dictation was being finished.
    waiting: VecDeque<Message>,
    machine: Machine,
    paster: Box<dyn Paster>,
    recording: Option<Recording>,
    last_id: u64,
    restore_at: Option<Instant>,
    ignore_keys_until: f64,
    /// Nothing was typed or clicked since the last paste, so the next one continues the same text.
    continues: bool,
}

/// Held while running, because two copies would insert everything twice. The system lets go of it even after a crash.
#[cfg(windows)]
fn claim_only_copy() -> Result<std::fs::File> {
    use std::os::windows::fs::OpenOptionsExt;
    const SHARING_VIOLATION: i32 = 32;
    let path = config::folder()?.join("running.lock");
    match std::fs::OpenOptions::new().write(true).create(true).truncate(true).share_mode(0).open(path) {
        Err(error) if error.raw_os_error() == Some(SHARING_VIOLATION) => Err("TinyFlow is already running".into()),
        result => Ok(result?),
    }
}

/// Held while running, because two copies would insert everything twice. The system lets go of it even after a crash.
#[cfg(target_os = "linux")]
fn claim_only_copy() -> Result<std::os::unix::net::UnixListener> {
    use std::os::linux::net::SocketAddrExt;
    use std::os::unix::{fs::MetadataExt, net};
    let user = std::fs::metadata(config::folder()?)?.uid();
    let name = net::SocketAddr::from_abstract_name(format!("tinyflow-{user}"))?;
    match net::UnixListener::bind_addr(&name) {
        Err(error) if error.kind() == std::io::ErrorKind::AddrInUse => Err("TinyFlow is already running".into()),
        result => Ok(result?),
    }
}

pub fn run() -> Result<()> {
    let _only_copy = claim_only_copy()?;
    let key = config::key()?;
    let models = speech::load_models()?;
    let (sender, messages) = mpsc::channel();
    let paster = connect(&key, &sender)?;
    println!("TinyFlow is running. Hold {key} and talk; let go to insert the text.");
    println!("Double-tap it for hands-free, Esc to cancel, Ctrl+C here to quit.");
    println!("Dictionary: {}", config::dictionary_path()?.display());
    App {
        models, sender, messages, paster,
        waiting: VecDeque::new(), machine: Machine::new(), recording: None, last_id: 0,
        restore_at: None, ignore_keys_until: 0.0, continues: false,
    }
    .run()
}

fn connect(key: &str, sender: &Sender<Message>) -> Result<Box<dyn Paster>> {
    #[cfg(target_os = "linux")]
    if crate::wayland::is_running() {
        // The virtual keyboard comes first, so that the desktop has noticed it by the time it is needed.
        let paster = crate::wayland::WaylandPaster::new()?;
        crate::wayland::watch(key, sender.clone())?;
        return Ok(Box::new(paster));
    }
    let paster = DesktopPaster::new()?;
    keyboard::watch(key, sender.clone());
    Ok(Box::new(paster))
}

impl App {
    fn run(mut self) -> Result<()> {
        loop {
            let message = match self.waiting.pop_front() {
                Some(message) => Some(message),
                None => match self.messages.recv_timeout(Duration::from_millis(100)) {
                    Ok(message) => Some(message),
                    Err(RecvTimeoutError::Timeout) => None,
                    Err(RecvTimeoutError::Disconnected) => return Ok(()),
                },
            };
            match message {
                Some(Message::Key { key, down, at }) => self.on_key(key, down, at),
                Some(Message::Audio(id, samples)) => self.on_audio(id, &samples),
                Some(Message::MicrophoneFailed(id, error)) if self.recording.as_ref().is_some_and(|r| r.id == id) => {
                    self.abandon(&format!("the microphone stopped: {error}"));
                }
                Some(Message::MicrophoneFailed(..)) | None => {}
                Some(Message::Fatal(error)) => return Err(error.into()),
            }
            if self.restore_at.is_some_and(|at| Instant::now() >= at) {
                self.restore_at = None;
                self.paster.restore();
            }
            if self.recording.as_ref().is_some_and(|r| r.started.elapsed() > MAXIMUM_LENGTH) {
                self.machine.reset();
                self.finish();
            }
        }
    }

    fn on_key(&mut self, key: Key, down: bool, at: f64) {
        if key != Key::Dictation {
            if at < self.ignore_keys_until {
                return;
            }
            self.continues &= !down;
        }
        match self.machine.handle(key, down, at) {
            Action::None => {}
            Action::Start => self.start("listening"),
            Action::StartHandsFree => self.start("listening hands-free, press the key again to insert"),
            Action::Finish => self.finish(),
            Action::Cancel => self.recording = None,
        }
    }

    fn on_audio(&mut self, id: u64, samples: &[f32]) {
        if let Some(recording) = self.recording.as_mut().filter(|r| r.id == id) {
            recording.speech.push(samples);
        }
    }

    fn start(&mut self, status: &str) {
        self.last_id += 1;
        match self.record(self.last_id) {
            Ok(recording) => {
                self.recording = Some(recording);
                println!("{status}...");
            }
            Err(error) => self.abandon(&error.to_string()),
        }
    }

    fn record(&self, id: u64) -> Result<Recording> {
        let microphone = Microphone::start(id, &self.sender)?;
        // Read again each time, so edits to the dictionary count at once.
        let speech = Speech::new(self.models, microphone.rate, &config::word_list()?)?;
        Ok(Recording { id, speech, started: Instant::now(), microphone: Some(microphone) })
    }

    fn abandon(&mut self, reason: &str) {
        self.recording = None;
        self.machine.reset();
        eprintln!("tinyflow: {reason}");
    }

    fn finish(&mut self) {
        let Some(id) = self.recording.as_ref().map(|r| r.id) else { return };
        let end = Instant::now() + TAIL;
        while let Ok(message) = self.messages.recv_timeout(end.saturating_duration_since(Instant::now())) {
            self.take_while_finishing(id, message);
            if Instant::now() >= end {
                break;
            }
        }
        // With the microphone off, what is still queued is all there is, however slow the computer.
        if let Some(recording) = &mut self.recording {
            recording.microphone = None;
        }
        while let Ok(message) = self.messages.try_recv() {
            self.take_while_finishing(id, message);
        }
        let Some(recording) = self.recording.take() else { return };
        let heard_sound = recording.speech.heard_sound;
        let text = match config::word_list() {
            Ok(words) => words.polish(&recording.speech.finish()),
            Err(error) => return eprintln!("tinyflow: {error}"),
        };
        if text.is_empty() {
            return println!("{}", if heard_sound { "didn't catch that" } else { "no sound from the microphone" });
        }
        self.insert(&text);
    }

    fn take_while_finishing(&mut self, id: u64, message: Message) {
        match message {
            Message::Audio(from, samples) => self.on_audio(from, &samples),
            Message::MicrophoneFailed(from, _) if from == id => {} // Keep what was heard.
            other => self.waiting.push_back(other),
        }
    }

    fn insert(&mut self, text: &str) {
        let spaced = if self.continues { format!(" {text}") } else { text.to_string() };
        self.restore_at = None;
        match self.paster.paste(&spaced) {
            Ok(()) => println!("> {text}"),
            // Shown so that the words are not lost.
            Err(error) => eprintln!("tinyflow: could not paste ({error}). The text was: {text}"),
        }
        if let Message::Key { at, .. } = Message::key(Key::Other, true) {
            self.ignore_keys_until = at + PASTE_ECHO;
        }
        self.restore_at = Some(Instant::now() + RESTORE_DELAY);
        self.continues = true;
    }
}
