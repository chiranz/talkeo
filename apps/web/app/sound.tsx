"use client";

// Soft, tactile sounds, made on the spot. They only ever answer something the visitor did.
import { useEffect, useState } from "react";

let muted = false;
let audio: { ctx: AudioContext; out: AudioNode } | undefined;
let stopHum: (() => void) | undefined;

function open() {
  if (audio) return audio;
  const ctx = new AudioContext(), out = ctx.createGain(), room = ctx.createConvolver(), wet = ctx.createGain();
  // A small, soft room.
  const echo = ctx.createBuffer(2, ctx.sampleRate * 0.9, ctx.sampleRate);
  for (const side of [0, 1]) {
    let last = 0;
    echo.getChannelData(side).forEach((_, i, data) => { last += 0.2 * (Math.random() * 2 - 1 - last); data[i] = last * Math.exp((-i / ctx.sampleRate) * 7); });
  }
  room.buffer = echo;
  out.gain.value = 0.5;
  wet.gain.value = 0.35;
  out.connect(ctx.destination);
  out.connect(room).connect(wet).connect(ctx.destination);
  return (audio = { ctx, out });
}

/** Runs once sound is allowed. Phones allow it only when a finger lifts, and by then an old sound is dropped. */
function sounding(make: (ctx: AudioContext, out: AudioNode, now: number) => void) {
  if (muted || typeof AudioContext === "undefined") return;
  const { ctx, out } = open(), asked = performance.now();
  if (ctx.state === "running") return make(ctx, out, ctx.currentTime);
  ctx.resume().then(() => { if (performance.now() - asked < 150) make(ctx, out, ctx.currentTime); }, () => {});
}

function tone(ctx: AudioContext, out: AudioNode, at: number, pitch: number, loud: number, length: number, from = pitch) {
  const wave = ctx.createOscillator(), level = ctx.createGain();
  wave.frequency.setValueAtTime(from, at);
  wave.frequency.exponentialRampToValueAtTime(pitch, at + 0.03);
  level.gain.setValueAtTime(0.0001, at);
  level.gain.exponentialRampToValueAtTime(loud, at + 0.005);
  level.gain.exponentialRampToValueAtTime(0.0001, at + length);
  wave.connect(level).connect(out);
  wave.start(at);
  wave.stop(at + length + 0.02);
}

const NOTES = [587.3, 659.3, 740, 880, 987.8];

export const sound = {
  /** Setting up takes a moment, so it is done before the first press. */
  prepare() { if (!muted && typeof AudioContext !== "undefined") open(); },
  down: () => sounding((ctx, out, now) => { tone(ctx, out, now, 92, 0.9, 0.18, 190); tone(ctx, out, now, 420, 0.06, 0.04, 900); }),
  up: () => sounding((ctx, out, now) => { tone(ctx, out, now, 150, 0.4, 0.12, 280); tone(ctx, out, now, 620, 0.04, 0.03, 1100); }),
  tick: () => sounding((ctx, out, now) => { tone(ctx, out, now, 240, 0.35, 0.09, 420); tone(ctx, out, now, 1400, 0.03, 0.03, 2200); }),
  /** One glassy note for each word that lands. */
  words: (count: number) => sounding((ctx, out, now) => {
    for (let i = 0; i < count; i++) for (const [ratio, loud, length] of [[1, 0.16, 1], [2.01, 0.04, 0.6], [2.99, 0.015, 0.4]]) tone(ctx, out, now + i * 0.06, NOTES[i % 5] * ratio, loud, length);
  }),
  hum(on: boolean) {
    stopHum?.();
    stopHum = undefined;
    if (!on) return;
    let ended = false;
    stopHum = () => { ended = true; };
    sounding((ctx, out, now) => {
      if (ended) return;
      const level = ctx.createGain();
      level.gain.setValueAtTime(0, now);
      level.gain.linearRampToValueAtTime(1, now + 0.2);
      level.connect(out);
      const waves = [[146.8, 0.1], [220, 0.05], [293.7, 0.035]].map(([pitch, loud], i) => {
        const wave = ctx.createOscillator(), part = ctx.createGain(), sway = ctx.createOscillator(), depth = ctx.createGain();
        wave.frequency.value = pitch;
        part.gain.value = loud;
        sway.frequency.value = 2.3 + i * 1.1;
        depth.gain.value = loud * 0.45;
        sway.connect(depth).connect(part.gain);
        wave.connect(part).connect(level);
        wave.start(now);
        sway.start(now);
        return [wave, sway];
      }).flat();
      stopHum = () => {
        level.gain.setTargetAtTime(0, ctx.currentTime, 0.06);
        waves.forEach((wave) => wave.stop(ctx.currentTime + 0.5));
      };
    });
  },
};

export function SoundSwitch() {
  const [on, setOn] = useState<boolean>();
  useEffect(() => {
    try { muted = localStorage.getItem("sound") === "off"; } catch {}
    setOn(!muted);
  }, []);
  if (on === undefined) return null;
  return (
    <button
      type="button"
      className="sound"
      role="switch"
      aria-checked={on}
      aria-label="Sound"
      onClick={() => {
        muted = on;
        if (on) sound.hum(false); else sound.tick();
        try { localStorage.setItem("sound", on ? "off" : "on"); } catch {}
        setOn(!on);
      }}
    >
      <svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
        <path d="M4 9.5v5h3.5L12 18.5v-13L7.5 9.5z" />
        {on ? <path d="M15.5 9a4.2 4.2 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11" /> : <path d="m16 9.5 5 5m0-5-5 5" />}
      </svg>
    </button>
  );
}
