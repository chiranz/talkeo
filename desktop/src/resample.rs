//! Turns microphone audio of any sample rate into the 16 kHz the model needs.

use std::f64::consts::PI;

const TARGET: f64 = 16_000.0;
/// Zero crossings of the filter on each side: more is sharper and slower.
const CROSSINGS: f64 = 12.0;

/// Windowed-sinc resampler for a stream that arrives in pieces.
pub struct Resampler {
    step: f64,
    cutoff: f64,
    reach: usize,
    input: Vec<f32>,
    position: f64,
}

impl Resampler {
    pub fn new(rate: u32) -> Resampler {
        let step = f64::from(rate) / TARGET;
        // Sounds above 8 kHz must be filtered out, or they come back as noise in the speech range.
        let cutoff = (1.0 / step).min(1.0) * 0.95;
        let reach = (CROSSINGS / cutoff).ceil() as usize;
        Resampler { step, cutoff, reach, input: vec![0.0; reach], position: reach as f64 }
    }

    pub fn push(&mut self, samples: &[f32]) -> Vec<f32> {
        self.input.extend_from_slice(samples);
        let mut output = Vec::new();
        while self.position as usize + self.reach + 1 < self.input.len() {
            let center = self.position as usize;
            let sum: f64 = (center - self.reach + 1..=center + self.reach)
                .map(|i| f64::from(self.input[i]) * self.weight(i as f64 - self.position))
                .sum();
            output.push(sum as f32);
            self.position += self.step;
        }
        let used = (self.position as usize).saturating_sub(self.reach).min(self.input.len());
        self.input.drain(..used);
        self.position -= used as f64;
        output
    }

    fn weight(&self, distance: f64) -> f64 {
        let x = PI * distance * self.cutoff;
        let sinc = if x.abs() < 1e-9 { 1.0 } else { x.sin() / x };
        let window = 0.5 + 0.5 * (PI * distance / self.reach as f64).cos();
        self.cutoff * sinc * window
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Loudness of a tone after resampling; a full-scale sine is about 0.71.
    fn loudness(rate: u32, tone: f64) -> (usize, f64) {
        let input: Vec<f32> = (0..rate).map(|i| (2.0 * PI * tone * f64::from(i) / f64::from(rate)).sin() as f32).collect();
        let mut resampler = Resampler::new(rate);
        let output: Vec<f32> = input.chunks(441).flat_map(|piece| resampler.push(piece)).collect();
        let middle = &output[1_000..15_000];
        (output.len(), (middle.iter().map(|x| f64::from(x * x)).sum::<f64>() / middle.len() as f64).sqrt())
    }

    #[test]
    fn speech_stays_and_high_tones_go() {
        for rate in [8_000, 16_000, 44_100, 48_000, 96_000] {
            let (length, speech) = loudness(rate, 1_000.0);
            assert!((15_950..=16_000).contains(&length), "{rate}: {length} samples for one second");
            assert!((speech - 0.707).abs() < 0.01, "{rate}: {speech}");
        }
        for rate in [44_100, 48_000, 96_000] {
            let (_, high) = loudness(rate, 10_000.0);
            assert!(high < 0.01, "{rate}: {high}");
        }
    }
}
