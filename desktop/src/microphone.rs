//! Captures the default input as mono, at whatever sample rate it runs.

use std::sync::mpsc::Sender;

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{ErrorKind, FromSample, SampleFormat, SizedSample, StreamConfig};

use crate::Result;
use crate::app::Message;

/// Records until dropped.
pub struct Microphone {
    _stream: cpal::Stream,
    pub rate: u32,
}

impl Microphone {
    /// `dictation` marks the messages, so late audio is never mixed into the next dictation.
    pub fn start(dictation: u64, messages: &Sender<Message>) -> Result<Microphone> {
        let device = cpal::default_host().default_input_device().ok_or("no microphone found")?;
        let config = device.default_input_config()?;
        let rate = config.sample_rate();
        let format = config.sample_format();
        let config: StreamConfig = config.into();
        let stream = match format {
            SampleFormat::F32 => open::<f32>(&device, config, dictation, messages),
            SampleFormat::I32 => open::<i32>(&device, config, dictation, messages),
            SampleFormat::I16 => open::<i16>(&device, config, dictation, messages),
            SampleFormat::U16 => open::<u16>(&device, config, dictation, messages),
            SampleFormat::U8 => open::<u8>(&device, config, dictation, messages),
            other => Err(format!("the microphone uses an unsupported format: {other}").into()),
        }?;
        stream.play()?;
        Ok(Microphone { _stream: stream, rate })
    }
}

fn open<T: SizedSample>(
    device: &cpal::Device, config: StreamConfig, dictation: u64, messages: &Sender<Message>,
) -> Result<cpal::Stream>
where
    f32: FromSample<T>,
{
    let channels = usize::from(config.channels);
    let (audio, failures) = (messages.clone(), messages.clone());
    let on_audio = move |data: &[T], _: &cpal::InputCallbackInfo| {
        let mono = |frame: &[T]| frame.iter().map(|&x| f32::from_sample_(x)).sum::<f32>() / channels as f32;
        let _ = audio.send(Message::Audio(dictation, data.chunks(channels).map(mono).collect()));
    };
    let on_error = move |error: cpal::Error| {
        let message = match error.kind() {
            // These are reported while the recording carries on.
            ErrorKind::DeviceChanged | ErrorKind::Xrun | ErrorKind::RealtimeDenied => return,
            // On Windows, also when another microphone became the default and this one still works.
            ErrorKind::StreamInvalidated => Message::MicrophoneInDoubt(dictation),
            _ => Message::MicrophoneFailed(dictation, error.to_string()),
        };
        let _ = failures.send(message);
    };
    Ok(device.build_input_stream(config, on_audio, on_error, None)?)
}
