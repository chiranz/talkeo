//! The speech engine: audio in, text out.

use std::path::PathBuf;

use tinyasr::{DEFAULT_CONTEXT_SCORE, Event, Models, Options, Session, Word};

use crate::Result;
use crate::resample::Resampler;
use crate::words::WordList;

/// Loads the model once; it is needed until the program ends.
pub fn load_models() -> Result<&'static Models> {
    let folder = models_folder()?;
    let mut models = Models::load_file(folder.join("en-ru-uk.tzf"), folder.join("silero_vad.onnx"))
        .map_err(|error| format!("could not load the speech model from {}: {error}. Run setup again", folder.display()))?;
    // More threads than fast cores makes it slower.
    models.set_threads(std::thread::available_parallelism().map_or(1, |n| (n.get() / 2).clamp(1, 4)));
    Ok(Box::leak(Box::new(models)))
}

fn models_folder() -> Result<PathBuf> {
    if let Some(folder) = std::env::var_os("TINYFLOW_MODELS") {
        return Ok(folder.into());
    }
    let program = std::env::current_exe()?.canonicalize()?;
    Ok(program.with_file_name("models"))
}

/// One dictation.
pub struct Speech {
    session: Session<'static>,
    resampler: Resampler,
    committed: Vec<Word>,
    pending: Vec<Word>,
    /// False if the microphone only gave silence, which usually means it is muted or not allowed.
    pub heard_sound: bool,
}

impl Speech {
    pub fn new(models: &'static Models, rate: u32, words: &WordList) -> Result<Speech> {
        let mut session = Session::new(models, "en", Options::default())?;
        // The engine uses 32 words. The newest are last in the dictionary, and matter most.
        let hints: Vec<&str> = words.hints.iter().flat_map(|line| line.split_whitespace()).collect();
        if !hints.is_empty() {
            let newest = hints[hints.len().saturating_sub(32)..].join(" ");
            session.set_context(&[(&newest, 1.0)], DEFAULT_CONTEXT_SCORE);
        }
        Ok(Speech { session, resampler: Resampler::new(rate), committed: vec![], pending: vec![], heard_sound: false })
    }

    pub fn push(&mut self, samples: &[f32]) {
        self.heard_sound |= samples.iter().any(|x| x.abs() > 1e-4);
        let samples = self.resampler.push(samples);
        let events = self.session.push(&samples);
        self.apply(events);
    }

    /// A second of silence, in microphone-sized pieces, lets the model hear that the last sentence is over.
    pub fn finish(mut self) -> String {
        for _ in 0..10 {
            let events = self.session.push(&[0.0; 1_600]);
            self.apply(events);
        }
        let events = self.session.finish();
        self.apply(events);
        self.committed.append(&mut self.pending);
        join(&self.committed)
    }

    fn apply(&mut self, events: Vec<Event>) {
        for event in events {
            match event {
                Event::Commit(words) => {
                    self.committed.extend(words);
                    self.pending.clear();
                }
                Event::Replace(words) => {
                    self.committed = words;
                    self.pending.clear();
                }
                Event::Partial { open, tail } => self.pending = [open, tail].concat(),
                Event::Eou { .. } => {}
            }
        }
    }
}

fn join(words: &[Word]) -> String {
    let mut text = String::new();
    for word in words {
        if !text.is_empty() && !word.join {
            text.push(' ');
        }
        text.push_str(&word.text);
    }
    text
}

pub fn transcribe_file(models: &'static Models, file: &str, words: &WordList) -> Result<String> {
    let mut wav = hound::WavReader::open(file)?;
    let format = wav.spec();
    let samples: Vec<f32> = match format.sample_format {
        hound::SampleFormat::Float => wav.samples::<f32>().collect::<std::result::Result<_, _>>()?,
        hound::SampleFormat::Int => {
            let full_scale = (1_i64 << (format.bits_per_sample - 1)) as f32;
            wav.samples::<i32>().map(|x| x.map(|x| x as f32 / full_scale)).collect::<std::result::Result<_, _>>()?
        }
    };
    if format.sample_rate < 1_000 || format.channels == 0 {
        return Err("this recording has no usable sample rate or channels".into());
    }
    let channels = usize::from(format.channels);
    let mono: Vec<f32> = samples.chunks(channels).map(|frame| frame.iter().sum::<f32>() / channels as f32).collect();
    let mut speech = Speech::new(models, format.sample_rate, words)?;
    for piece in mono.chunks(format.sample_rate as usize / 10) {
        speech.push(piece);
    }
    Ok(speech.finish())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn models() -> &'static Models {
        let folder = concat!(env!("CARGO_MANIFEST_DIR"), "/../Vendor/Models");
        Box::leak(Box::new(Models::load_file(format!("{folder}/en-ru-uk.tzf"), format!("{folder}/silero_vad.onnx")).unwrap()))
    }

    /// Runs the real model on the same recording as the Mac tests.
    #[test]
    fn real_speech() {
        let words = WordList::parse("TypeScript\nnext js => Next.js\npostguzz => Postgres");
        let file = concat!(env!("CARGO_MANIFEST_DIR"), "/../Tests/TinyFlowCoreTests/Fixtures/dictation.wav");
        let text = words.polish(&transcribe_file(models(), file, &words).unwrap());
        for phrase in ["Open the pull request for the Next.js app", "TypeScript build", "ask Claude to review the API route."] {
            assert!(text.contains(phrase), "missing \"{phrase}\" in: {text}");
        }
    }

    #[test]
    fn silence_gives_no_text() {
        let mut speech = Speech::new(models(), 48_000, &WordList::parse("TypeScript")).unwrap();
        for _ in 0..20 {
            speech.push(&[0.0; 4_800]);
        }
        assert!(!speech.heard_sound);
        assert_eq!(speech.finish(), "");
    }
}
