"use client";

import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { sound } from "./sound";

const HEADLINE = "Hold a key. Talk. Let go.";
const SENTENCES = ["Think faster than you type.", "Own your data.", "Works offline."].map((text) => text.split(" "));
const WORD_MS = 270;
const TAP_MS = 250;
const BARS = 72;
const EASE = "cubic-bezier(.16, 1, .3, 1)";

// The outline of the wave: a few phrases of speech, the same on every visit.
const loudness = (i: number) => 0.14 + 0.86 * Math.abs(Math.sin(i * 0.23 + 0.5) * Math.sin(i * 0.071 + 1.1)) * (0.6 + 0.4 * Math.abs(Math.sin(i * 1.9)));

type Phase = "idle" | "listening" | "transcribing" | "tapped";

/** The headline is the text field: hold the key and an example is spoken into it. It never opens the microphone. */
export function HoldToTalk() {
  const [phase, setPhase] = useState<Phase>("idle");
  const [turn, setTurn] = useState(0);
  const [heard, setHeard] = useState(0);
  const [typed, setTyped] = useState<string[]>();
  const startedAt = useRef(0);
  const holding = useRef(false);
  const timers = useRef<number[]>([]);
  const headline = useRef<HTMLSpanElement>(null);
  const said = useRef<HTMLParagraphElement>(null);
  const from = useRef<DOMRect[]>([]);

  const sentence = SENTENCES[turn % SENTENCES.length];

  function clear() {
    timers.current.forEach((timer) => clearTimeout(timer));
    timers.current = [];
  }
  const later = (ms: number, action: () => void) => timers.current.push(window.setTimeout(action, ms));
  useEffect(() => () => { clear(); sound.hum(false); }, []);

  // Each word flies from where it was heard to its place in the headline.
  useLayoutEffect(() => {
    if (!typed || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    headline.current?.querySelectorAll<HTMLElement>("[data-word]").forEach((word, i) => {
      const start = from.current[i], end = word.getBoundingClientRect();
      if (!start) return;
      const x = start.left + start.width / 2 - end.left - end.width / 2, y = start.top + start.height / 2 - end.top - end.height / 2;
      word.animate(
        [
          { transform: `translate(${x}px, ${y}px) scale(${start.height / end.height})`, filter: "blur(0)" },
          { filter: "blur(5px)", offset: 0.3 },
          { transform: "none", filter: "blur(0)" },
        ],
        { duration: 620, delay: i * 35, easing: EASE, fill: "backwards" },
      );
    });
  }, [typed]);

  // Timed by the events themselves, so that a busy moment cannot turn a tap into a hold.
  function press(at = performance.now()) {
    if (holding.current || phase === "transcribing") return;
    clear();
    holding.current = true;
    startedAt.current = at;
    setHeard(0);
    setPhase("listening");
    sound.down();
    sound.hum(true);
    sentence.forEach((_, i) => later((i + 1) * WORD_MS, () => setHeard(i + 1)));
  }

  function release(at = performance.now()) {
    if (!holding.current) return;
    holding.current = false;
    clear();
    sound.hum(false);
    sound.up();
    const time = at - startedAt.current;
    const count = Math.min(sentence.length, Math.floor(time / WORD_MS));
    if (time < TAP_MS || count === 0) {
      setPhase("tapped");
      later(1800, () => setPhase("idle"));
      return;
    }
    setHeard(count);
    setPhase("transcribing");
    later(450, () => {
      from.current = [...said.current!.querySelectorAll("[data-heard]")].map((word) => word.getBoundingClientRect());
      setTyped(sentence.slice(0, count));
      sound.words(count);
      setTurn((n) => n + 1);
      setPhase("idle");
    });
  }

  const label = phase === "tapped" ? "Keep holding" : phase === "listening" && heard === sentence.length ? "Now let go" : "Hold me";

  return (
    <div className="demo" data-phase={phase} data-touched={typed || phase !== "idle" ? "" : undefined}>
      <h1>
        <span className="sr-only">{HEADLINE}</span>
        {/* Every text the headline can hold shares one space, so nothing below it moves. */}
        <span className="headline" aria-hidden="true">
          <span className="sizer">Hold a key.<br />Talk. Let go.</span>
          {SENTENCES.map((words) => words.join(" ")).map((text) => <span className="sizer" key={text}>{text}</span>)}
          <span className="written" ref={headline} key={turn}>
            {(typed ?? HEADLINE.split(" ")).map((word, i) => <span key={i}><span data-word>{word}</span> {!typed && i === 2 && <br />}</span>)}
            <span className="caret" />
          </span>
        </span>
      </h1>

      <p className="said" ref={said} aria-hidden="true">
        {(phase === "listening" || phase === "transcribing") &&
          sentence.map((word, i) => <span key={i} data-heard={i < heard ? "" : undefined}>{word}</span>)}
      </p>

      <div className="voice">
        <button
          type="button"
          className="key"
          aria-label="fn. Hold to play an example"
          aria-describedby="demo-note"
          onPointerDown={(event) => {
            if (event.button !== 0) return;
            event.currentTarget.setPointerCapture(event.pointerId);
            press(event.timeStamp);
          }}
          onPointerEnter={sound.prepare}
          onFocus={sound.prepare}
          onPointerUp={(event) => release(event.timeStamp)}
          onPointerCancel={(event) => release(event.timeStamp)}
          onContextMenu={(event) => event.preventDefault()}
          onKeyDown={(event) => {
            if (event.key !== " " && event.key !== "Enter") return;
            event.preventDefault();
            if (!event.repeat) press(event.timeStamp);
          }}
          onKeyUp={(event) => {
            if (event.key !== " " && event.key !== "Enter") return;
            event.preventDefault();
            release(event.timeStamp);
          }}
          onBlur={() => release()}
          onClick={(event) => {
            // Screen readers click without holding, so play the whole sentence for them.
            if (event.detail !== 0 || holding.current) return;
            press();
            later(sentence.length * WORD_MS + 200, release);
          }}
        >
          <span>fn</span>
          <small>{label}</small>
        </button>
        <div className="wave" aria-hidden="true">
          {Array.from({ length: BARS }, (_, i) => <i key={i} style={{ "--i": i, "--h": loudness(i).toFixed(3) } as React.CSSProperties} />)}
        </div>
      </div>
      <p className="sr-only" aria-live="polite">{typed?.join(" ")}</p>
    </div>
  );
}
