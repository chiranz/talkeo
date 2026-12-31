//! Decides what each key event means for dictation. The Mac app has the same rules in Hotkey.swift, except that here
//! keys are only watched, never hidden from other apps.
#![cfg_attr(target_os = "macos", allow(dead_code))]

use std::sync::mpsc::Receiver;
use std::time::Duration;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Key {
    Dictation,
    Escape,
    Other,
    MouseButton,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Action {
    None,
    Start,
    StartHandsFree,
    Finish,
    Cancel,
}

#[derive(Clone, Copy, PartialEq)]
enum Mode {
    Idle,
    Holding,
    HandsFree,
    /// Pressed to end hands-free. The text waits for the release, so the held key does not mix with the paste.
    Ending,
}

const TAP_LENGTH: f64 = 0.3;
const DOUBLE_TAP_GAP: f64 = 0.4;
/// A held key repeats after a second at the latest, so a press after a longer pause is a new one.
const LONGEST_REPEAT: f64 = 1.5;

pub struct Machine {
    mode: Mode,
    is_down: bool,
    pressed_at: f64,
    /// The last press or repeat of the dictation key.
    seen_at: f64,
    tapped_at: f64,
}

impl Machine {
    pub fn new() -> Machine {
        Machine { mode: Mode::Idle, is_down: false, pressed_at: f64::NEG_INFINITY, seen_at: f64::NEG_INFINITY, tapped_at: f64::NEG_INFINITY }
    }

    /// `at` is in seconds, on any steady clock.
    pub fn handle(&mut self, key: Key, down: bool, at: f64) -> Action {
        if key == Key::Dictation && down {
            let is_repeat = self.is_down && at - self.seen_at < LONGEST_REPEAT;
            self.seen_at = at;
            if self.is_down && !is_repeat {
                // The release was missed, for example behind the lock screen.
                if matches!(self.mode, Mode::Holding | Mode::Ending) {
                    return self.stop(Action::Finish);
                }
                self.is_down = false;
            }
        }
        match (key, down) {
            (Key::Dictation, _) if down == self.is_down => Action::None, // key repeat
            (Key::Dictation, true) => self.press(at),
            (Key::Dictation, false) => self.release(at),
            (Key::Escape, true) if self.mode != Mode::Idle => self.stop(Action::Cancel),
            // Another key during a hold means it was a shortcut, such as Ctrl+C. Hands-free carries on.
            (Key::Escape | Key::Other, true) if self.mode == Mode::Holding => self.stop(Action::Cancel),
            _ => Action::None,
        }
    }

    fn press(&mut self, at: f64) -> Action {
        self.is_down = true;
        self.pressed_at = at;
        if self.mode == Mode::HandsFree {
            self.mode = Mode::Ending;
            return Action::None;
        }
        let is_second_tap = at - self.tapped_at < DOUBLE_TAP_GAP;
        self.tapped_at = f64::NEG_INFINITY;
        self.mode = if is_second_tap { Mode::HandsFree } else { Mode::Holding };
        if is_second_tap { Action::StartHandsFree } else { Action::Start }
    }

    fn release(&mut self, at: f64) -> Action {
        self.is_down = false;
        match self.mode {
            Mode::Ending => self.stop(Action::Finish),
            Mode::Holding if at - self.pressed_at < TAP_LENGTH => {
                self.tapped_at = at;
                self.stop(Action::Cancel)
            }
            Mode::Holding => self.stop(Action::Finish),
            Mode::Idle | Mode::HandsFree => Action::None,
        }
    }

    fn stop(&mut self, action: Action) -> Action {
        self.mode = Mode::Idle;
        action
    }

    /// While it is, a paste would mix with it.
    pub fn is_key_down(&self) -> bool {
        self.is_down
    }

    pub fn is_holding(&self) -> bool {
        self.mode == Mode::Holding
    }

    /// The dictation ended by itself, for example because the microphone was unplugged.
    pub fn reset(&mut self) {
        self.mode = Mode::Idle;
    }
}

/// On X11 a held key repeats as release and press, over and over. Passes keys on without those pairs, by holding back
/// each release of the dictation key for a moment. Returns when `keys` closes.
pub fn drop_repeats(keys: &Receiver<(Key, bool, f64)>, mut pass_on: impl FnMut((Key, bool, f64))) {
    const MOMENT: Duration = Duration::from_millis(25);
    while let Ok(event) = keys.recv() {
        if (event.0, event.1) != (Key::Dictation, false) {
            pass_on(event);
            continue;
        }
        match keys.recv_timeout(MOMENT) {
            Ok((Key::Dictation, true, at)) => pass_on((Key::Dictation, true, at)), // a plain repeat now
            Ok(next) => {
                pass_on(event);
                pass_on(next);
            }
            Err(_) => pass_on(event),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::mpsc;

    fn run(events: &[(Key, bool, f64)]) -> Vec<Action> {
        let mut machine = Machine::new();
        events.iter().map(|&(key, down, at)| machine.handle(key, down, at)).collect()
    }

    use Action::*;
    use Key::*;

    #[test]
    fn hold_and_release() {
        let repeats = [(Dictation, true, 0.0), (Dictation, true, 0.5), (Dictation, true, 0.6), (Dictation, false, 2.0)];
        assert_eq!(run(&repeats), [Start, None, None, Finish]);
    }

    #[test]
    fn repeats_on_x11_are_one_long_press() {
        let (sender, keys) = mpsc::channel();
        sender.send((Dictation, true, 0.0)).unwrap();
        for i in 0..20 {
            let at = 0.5 + f64::from(i) * 0.03;
            sender.send((Dictation, false, at)).unwrap();
            sender.send((Dictation, true, at)).unwrap();
        }
        sender.send((Dictation, false, 1.2)).unwrap();
        drop(sender);
        let mut machine = Machine::new();
        let mut actions = vec![];
        drop_repeats(&keys, |(key, down, at)| actions.push(machine.handle(key, down, at)));
        actions.retain(|action| *action != None);
        assert_eq!(actions, [Start, Finish]);
    }

    #[test]
    fn press_after_a_missed_release_is_not_ignored() {
        assert_eq!(run(&[(Dictation, true, 0.0), (Dictation, true, 60.0), (Dictation, false, 60.1), (Dictation, true, 61.0)]),
                   [Start, Finish, None, Start]);
        let after_cancel = [(Dictation, true, 0.0), (Escape, true, 1.0), (Dictation, true, 60.0), (Dictation, false, 62.0)];
        assert_eq!(run(&after_cancel), [Start, Cancel, Start, Finish]);
        let ending_hands_free = [
            (Dictation, true, 0.0), (Dictation, false, 0.1), (Dictation, true, 0.3), (Dictation, false, 0.4),
            (Dictation, true, 9.0), (Dictation, true, 60.0), (Dictation, false, 60.1),
        ];
        assert_eq!(run(&ending_hands_free), [Start, Cancel, StartHandsFree, None, None, Finish, None]);
        let slow_repeats = [(Dictation, true, 0.0), (Dictation, true, 1.0), (Dictation, true, 2.0), (Dictation, false, 3.0)];
        assert_eq!(run(&slow_repeats), [Start, None, None, Finish]);
    }

    #[test]
    fn single_tap_inserts_nothing() {
        assert_eq!(run(&[(Dictation, true, 0.0), (Dictation, false, 0.1), (Dictation, true, 5.0)]), [Start, Cancel, Start]);
    }

    #[test]
    fn double_tap_is_hands_free_until_the_next_press_is_released() {
        let events = [
            (Dictation, true, 0.0), (Dictation, false, 0.1), (Dictation, true, 0.3), (Dictation, false, 0.4),
            (Other, true, 1.0), (Dictation, true, 9.0), (Dictation, false, 9.1), (Dictation, true, 9.2),
        ];
        assert_eq!(run(&events), [Start, Cancel, StartHandsFree, None, None, None, Finish, Start]);
    }

    #[test]
    fn slow_taps_are_not_a_double_tap() {
        assert_eq!(run(&[(Dictation, true, 0.0), (Dictation, false, 0.1), (Dictation, true, 0.6)]), [Start, Cancel, Start]);
    }

    #[test]
    fn shortcuts_and_escape_cancel() {
        assert_eq!(run(&[(Dictation, true, 0.0), (Other, true, 1.0), (Dictation, false, 2.0)]), [Start, Cancel, None]);
        assert_eq!(run(&[(Escape, true, 0.0), (Dictation, true, 1.0), (Escape, true, 2.0)]), [None, Start, Cancel]);
        assert_eq!(run(&[(Dictation, true, 0.0), (MouseButton, true, 1.0), (Dictation, false, 2.0)]), [Start, None, Finish]);
    }
}
