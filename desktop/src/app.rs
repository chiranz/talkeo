//! Runs a dictation from key press to pasted text. Keys and audio arrive as messages from other threads.

use std::collections::VecDeque;
use std::ops::Range;
use std::sync::OnceLock;
use std::sync::mpsc::{self, Receiver, RecvTimeoutError, Sender};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use tinyasr::Models;

use crate::hotkey::{Action, Key, Machine};
use crate::keyboard::{self, DesktopPaster, Paster};
use crate::microphone::Microphone;
use crate::speech::{self, Speech};
use crate::words::WordList;
use crate::{Result, config};

pub enum Message {
    Key { key: Key, down: bool, at: f64 },
    Audio(u64, Vec<f32>),
    MicrophoneFailed(u64, String),
    /// It may have stopped, or carry on.
    MicrophoneInDoubt(u64),
    SpeechFailed(u64, String),
    Recognised { raw: String, heard_sound: bool },
    Fatal(String),
}

impl Message {
    #[cfg(target_os = "linux")]
    pub fn key(key: Key, down: bool) -> Message {
        Message::Key { key, down, at: seconds() }
    }
}

/// On the clock that key events are stamped with.
pub fn seconds() -> f64 {
    static START: OnceLock<Instant> = OnceLock::new();
    START.get_or_init(Instant::now).elapsed().as_secs_f64()
}

/// People let go of the key slightly before the last word ends.
const TAIL: Duration = Duration::from_millis(150);
/// Slow apps read the clipboard late, so it is given back after a moment rather than at once.
const RESTORE_DELAY: Duration = Duration::from_secs(1);
/// Our own paste shows up as key presses. They arrive within this time.
const PASTE_ECHO: f64 = 0.15;
/// A microphone in doubt that sends nothing for this long has stopped.
const LONGEST_GAP: Duration = Duration::from_secs(2);
const MAXIMUM_LENGTH: Duration = Duration::from_secs(20 * 60);

enum Sound {
    Samples(Vec<f32>),
    /// That was all. The dictation before this one, if any, has to report its text first.
    End(Option<JoinHandle<()>>),
}

struct Recording {
    id: u64,
    /// To the thread that turns it into text. Dropping this cancels.
    sound: Sender<Sound>,
    recogniser: JoinHandle<()>,
    started: Instant,
    microphone: Option<Microphone>,
    heard_at: Instant,
    is_in_doubt: bool,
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
    /// The last dictation that is being turned into text.
    recognising: Option<JoinHandle<()>>,
    /// Recognised, but the dictation key is down again and would mix with the paste.
    ready: VecDeque<String>,
    restore_at: Option<Instant>,
    ignore_keys: Range<f64>,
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

/// In the older Windows console a click selects text, and while it does every program that prints there stands still.
#[cfg(windows)]
fn keep_running_when_clicked() {
    use std::ffi::c_void;
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetStdHandle(which: u32) -> *mut c_void;
        fn GetConsoleMode(console: *mut c_void, mode: *mut u32) -> i32;
        fn SetConsoleMode(console: *mut c_void, mode: u32) -> i32;
    }
    const INPUT: u32 = -10_i32 as u32;
    const QUICK_EDIT: u32 = 0x40;
    const EXTENDED_FLAGS: u32 = 0x80;
    let mut mode = 0;
    // Without a console the second call fails, and there is nothing to change.
    unsafe {
        let console = GetStdHandle(INPUT);
        if GetConsoleMode(console, &mut mode) != 0 {
            SetConsoleMode(console, mode & !QUICK_EDIT | EXTENDED_FLAGS);
        }
    }
}

pub fn run() -> Result<()> {
    let _only_copy = claim_only_copy()?;
    #[cfg(windows)]
    keep_running_when_clicked();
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
        recognising: None, ready: VecDeque::new(), restore_at: None, ignore_keys: 0.0..0.0, continues: false,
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

/// Turns one dictation into text, on its own thread, so that keys are never kept waiting.
fn recognise(
    models: &'static Models, rate: u32, words: &WordList, sounds: &Receiver<Sound>, sender: &Sender<Message>,
) -> Result<()> {
    let mut speech = Speech::new(models, rate, words)?;
    while let Ok(sound) = sounds.recv() {
        match sound {
            Sound::Samples(samples) => speech.push(&samples),
            Sound::End(previous) => {
                let heard_sound = speech.heard_sound;
                let raw = speech.finish();
                if let Some(previous) = previous {
                    let _ = previous.join();
                }
                let _ = sender.send(Message::Recognised { raw, heard_sound });
                return Ok(());
            }
        }
    }
    Ok(()) // Cancelled.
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
                Some(Message::Audio(id, samples)) => self.on_audio(id, samples),
                Some(Message::MicrophoneFailed(id, error)) if self.recording.as_ref().is_some_and(|r| r.id == id) => {
                    self.on_microphone_lost(&error);
                }
                Some(Message::MicrophoneInDoubt(id)) => {
                    if let Some(recording) = self.recording.as_mut().filter(|r| r.id == id) {
                        recording.is_in_doubt = true;
                    }
                }
                Some(Message::SpeechFailed(id, error)) => {
                    eprintln!("tinyflow: {error}");
                    if self.recording.as_ref().is_some_and(|r| r.id == id) {
                        self.recording = None;
                        self.machine.reset();
                    }
                }
                Some(Message::MicrophoneFailed(..)) | None => {}
                Some(Message::Recognised { raw, heard_sound }) => self.on_recognised(&raw, heard_sound),
                Some(Message::Fatal(error)) => return Err(error.into()),
            }
            // A key press can still be waiting its turn.
            if self.waiting.is_empty() && !self.machine.is_key_down() {
                if let Some(text) = self.ready.pop_front() {
                    self.insert(&text);
                }
            }
            if self.restore_at.is_some_and(|at| Instant::now() >= at) {
                self.restore_at = None;
                self.paster.restore();
            }
            if self.recording.as_ref().is_some_and(|r| {
                r.is_in_doubt && r.microphone.is_some() && r.heard_at.elapsed() > LONGEST_GAP
            }) {
                self.on_microphone_lost("nothing arrives from it any more");
            }
            if self.recording.as_ref().is_some_and(|r| r.started.elapsed() > MAXIMUM_LENGTH) {
                self.machine.reset();
                self.finish();
            }
        }
    }

    fn on_key(&mut self, key: Key, down: bool, at: f64) {
        if key != Key::Dictation {
            if self.ignore_keys.contains(&at) {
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

    fn on_audio(&mut self, id: u64, samples: Vec<f32>) {
        if let Some(recording) = self.recording.as_mut().filter(|r| r.id == id) {
            recording.heard_at = Instant::now();
            let _ = recording.sound.send(Sound::Samples(samples));
        }
    }

    fn start(&mut self, status: &str) {
        self.last_id += 1;
        match self.record(self.last_id) {
            Ok(recording) => {
                self.recording = Some(recording);
                println!("{status}...");
            }
            Err(error) => {
                self.recording = None;
                self.machine.reset();
                eprintln!("tinyflow: {error}");
            }
        }
    }

    fn record(&self, id: u64) -> Result<Recording> {
        let microphone = Microphone::start(id, &self.sender)?;
        // Read again each time, so edits to the dictionary count at once.
        let words = config::word_list_or_empty();
        let (sound, sounds) = mpsc::channel();
        let (models, rate, sender) = (self.models, microphone.rate, self.sender.clone());
        let recogniser = thread::spawn(move || {
            if let Err(error) = recognise(models, rate, &words, &sounds, &sender) {
                let _ = sender.send(Message::SpeechFailed(id, error.to_string()));
            }
        });
        Ok(Recording { id, sound, recogniser, started: Instant::now(), microphone: Some(microphone), heard_at: Instant::now(), is_in_doubt: false })
    }

    /// What was heard so far still counts. While the key is held, letting go of it ends the dictation.
    fn on_microphone_lost(&mut self, reason: &str) {
        // Some keep failing over and over, so say it once and close it.
        if self.recording.as_mut().and_then(|r| r.microphone.take()).is_some() {
            eprintln!("tinyflow: the microphone stopped: {reason}");
        }
        if !self.machine.is_holding() {
            self.machine.reset();
            self.finish();
        }
    }

    fn finish(&mut self) {
        let Some(id) = self.recording.as_ref().map(|r| r.id) else { return };
        let end = Instant::now() + TAIL;
        while let Ok(message) = self.messages.recv_timeout(end.saturating_duration_since(Instant::now())) {
            // The next dictation begins, and its first word belongs there.
            let is_next = matches!(message, Message::Key { key: Key::Dictation, down: true, .. });
            self.take_while_finishing(id, message);
            if is_next || Instant::now() >= end {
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
        let _ = recording.sound.send(Sound::End(self.recognising.take()));
        self.recognising = Some(recording.recogniser);
    }

    fn on_recognised(&mut self, raw: &str, heard_sound: bool) {
        let text = config::word_list_or_empty().polish(raw);
        if text.is_empty() {
            println!("{}", if heard_sound { "didn't catch that" } else { "no sound from the microphone" });
        } else {
            self.ready.push_back(text);
        }
    }

    fn take_while_finishing(&mut self, id: u64, message: Message) {
        match message {
            Message::Audio(from, samples) => self.on_audio(from, samples),
            Message::MicrophoneFailed(from, _) if from == id => {} // Keep what was heard.
            other => self.waiting.push_back(other),
        }
    }

    fn insert(&mut self, text: &str) {
        let spaced = if self.continues { format!(" {text}") } else { text.to_string() };
        self.restore_at = None;
        let start = seconds();
        let result = self.paster.paste(&spaced);
        self.ignore_keys = start..seconds() + PASTE_ECHO;
        self.restore_at = Some(Instant::now() + RESTORE_DELAY);
        self.continues = result.is_ok();
        match result {
            Ok(()) => println!("> {text}"),
            // Shown so that the words are not lost.
            Err(error) => eprintln!("tinyflow: could not paste ({error}). The text was: {text}"),
        }
    }
}
