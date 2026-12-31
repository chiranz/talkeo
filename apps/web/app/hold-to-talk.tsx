"use client";

import { useEffect, useRef, useState } from "react";

// What is said, and what Talkeo writes. They differ where the dictionary has a rule.
type Word = string | { said: string; written: string };

const SENTENCES: Word[][] = [
  ["hold", "the", "key,", "say", "what", "you", "mean,", "and", "let", "go."],
  ["the", { said: "next js", written: "Next.js" }, "build", "is", "green,", "so", "ship", "it", "today."],
  ["none", "of", "this", "went", "to", "a", "server."],
];
const WORD_MS = 270;
const TAP_MS = 250;
const BARS = 15;

const said = (word: Word) => (typeof word === "string" ? word : word.said).replace(/[.,]$/, "");
const written = (words: Word[]) => {
  const text = words.map((word) => (typeof word === "string" ? word : word.written)).join(" ").replace(/,$/, "");
  return text.charAt(0).toUpperCase() + text.slice(1);
};

type Phase = "idle" | "listening" | "transcribing" | "tapped";

/** Plays an example of a dictation. It never opens the microphone. */
export function HoldToTalk() {
  const [phase, setPhase] = useState<Phase>("idle");
  const [turn, setTurn] = useState(0);
  const [heard, setHeard] = useState(0);
  const [inserted, setInserted] = useState<string[]>([]);
  const startedAt = useRef(0);
  const holding = useRef(false);
  const timers = useRef<number[]>([]);

  const sentence = SENTENCES[turn % SENTENCES.length];

  function clear() {
    timers.current.forEach((timer) => clearTimeout(timer));
    timers.current = [];
  }
  const later = (ms: number, action: () => void) => timers.current.push(window.setTimeout(action, ms));
  useEffect(() => clear, []);

  function press() {
    if (holding.current || phase === "transcribing") return;
    clear();
    holding.current = true;
    startedAt.current = performance.now();
    if (turn > 0 && turn % SENTENCES.length === 0) setInserted([]);
    setHeard(0);
    setPhase("listening");
    sentence.forEach((_, i) => later((i + 1) * WORD_MS, () => setHeard(i + 1)));
  }

  function release() {
    if (!holding.current) return;
    holding.current = false;
    clear();
    const time = performance.now() - startedAt.current;
    const count = Math.min(sentence.length, Math.floor(time / WORD_MS));
    if (time < TAP_MS || count === 0) {
      setPhase("tapped");
      later(1800, () => setPhase("idle"));
      return;
    }
    setPhase("transcribing");
    later(450, () => {
      setInserted((texts) => [...texts, written(sentence.slice(0, count))]);
      setTurn((n) => n + 1);
      setPhase("idle");
    });
  }

  return (
    <div className="demo" data-phase={phase}>
      <div className="field">
        <p>
          {inserted.map((text, i) => <span key={i}>{text} </span>)}
          <span className="caret" aria-hidden="true" />
        </p>
      </div>

      <div className="stage">
        <p className="said" aria-hidden="true">
          {phase === "listening" &&
            sentence.map((word, i) => <span key={i} data-heard={i < heard || undefined}>{said(word)} </span>)}
        </p>
        <div className="bar" aria-hidden="true">
          {phase === "tapped" ? (
            <span className="note">Keep holding while you talk</span>
          ) : (
            <span className="wave">
              {Array.from({ length: BARS }, (_, i) => <i key={i} style={{ "--i": i } as React.CSSProperties} />)}
            </span>
          )}
        </div>
      </div>

      <div className="keys">
        <button
          type="button"
          className="key fn"
          aria-describedby="demo-note"
          onPointerDown={(event) => {
            if (event.button !== 0) return;
            event.currentTarget.setPointerCapture(event.pointerId);
            press();
          }}
          onPointerUp={release}
          onPointerCancel={release}
          onContextMenu={(event) => event.preventDefault()}
          onKeyDown={(event) => {
            if (event.key !== " " && event.key !== "Enter") return;
            event.preventDefault();
            if (!event.repeat) press();
          }}
          onKeyUp={(event) => {
            if (event.key !== " " && event.key !== "Enter") return;
            event.preventDefault();
            release();
          }}
          onBlur={release}
          onClick={(event) => {
            // Screen readers click without holding, so play the whole sentence for them.
            if (event.detail !== 0 || holding.current) return;
            press();
            later(sentence.length * WORD_MS + 200, release);
          }}
        >
          <span>fn</span>
          <small>hold me</small>
        </button>
        <span className="key" aria-hidden="true"><small>control</small></span>
        <span className="key" aria-hidden="true"><small>option</small></span>
        <span className="key" aria-hidden="true"><small>command</small></span>
        <span className="key space" aria-hidden="true" />
      </div>
      <p className="demo-note" id="demo-note">
        This plays an example. The page never uses your microphone.
      </p>
      <p className="sr-only" aria-live="polite">{inserted.at(-1)}</p>
    </div>
  );
}
