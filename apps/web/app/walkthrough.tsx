"use client";

// Talkeo's own window (Sources/Talkeo/MainWindow.swift, HistoryView.swift), shown in use. Each scene plays once when
// it is reached, and stops as soon as somebody uses it. Without JavaScript, or with reduced motion, its end shows.
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { sound } from "./sound";

const useLayout = typeof window === "undefined" ? useEffect : useLayoutEffect;

type Cue = "tick" | "hum" | "words";

/** Walks through the steps, each lasting its number of milliseconds. The cues sound only when a visitor started it. */
function useSteps(times: number[], cues: Record<number, Cue>, show?: (step: number) => void) {
  const last = times.length;
  const [step, setStep] = useState(last);
  const [playing, setPlaying] = useState(false);
  const ref = useRef<HTMLDivElement>(null);
  const timers = useRef<number[]>([]);
  const go = (n: number) => { setStep(n); show?.(n); };
  const stop = () => { sound.hum(false); timers.current.forEach(clearTimeout); timers.current = []; setPlaying(false); };
  const hear = (n: number) => {
    const cue = cues[n];
    sound.hum(cue === "hum");
    if (cue === "tick") sound.tick();
    if (cue === "words") sound.words(3);
  };
  const play = (from = 0, aloud = true) => {
    stop();
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return go(last);
    go(from);
    if (aloud) hear(from);
    setPlaying(true);
    let wait = 0;
    for (let n = from; n < last; n++) timers.current.push(window.setTimeout(() => { go(n + 1); if (aloud) hear(n + 1); if (n + 1 === last) setPlaying(false); }, (wait += times[n])));
  };
  useEffect(() => {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    go(0);
    const observer = new IntersectionObserver(([entry]) => {
      if (!entry.isIntersecting) return;
      observer.disconnect();
      play(0, false);
    }, { threshold: 0.6 });
    observer.observe(ref.current!);
    return () => { observer.disconnect(); sound.hum(false); timers.current.forEach(clearTimeout); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  return { step, playing, ref, stop, play };
}

/** The mouse pointer of a scene. It glides to whatever carries `data-spot={at}`. */
function Pointer({ at, press }: { at?: string; press?: boolean }) {
  const ref = useRef<SVGSVGElement>(null);
  useLayout(() => {
    const pointer = ref.current!, stage = pointer.parentElement!, spot = at && stage.querySelector(`[data-spot="${at}"]`);
    if (!spot) return;
    const a = stage.getBoundingClientRect(), b = spot.getBoundingClientRect();
    pointer.style.translate = `${b.left - a.left + b.width / 2}px ${b.top - a.top + b.height / 2}px`;
  }, [at]);
  return (
    <svg ref={ref} className="pointer" data-shown={at ? "" : undefined} data-press={press ? "" : undefined} viewBox="0 0 24 24" aria-hidden="true">
      <path d="M4 2.5v17l4.6-4.2 2.9 6.5 3-1.3-2.9-6.4 6.2-.4z" fill="#000" stroke="#fff" strokeWidth="1.6" strokeLinejoin="round" />
    </svg>
  );
}

function Bar({ open }: { open: boolean }) {
  return (
    <div className="bar" data-open={open ? "" : undefined} aria-hidden="true">
      <span>{Array.from({ length: 15 }, (_, i) => <i key={i} style={{ "--i": i } as React.CSSProperties} />)}</span>
    </div>
  );
}

type Tab = "History" | "Settings";

function AppWindow({ tab, choose, children }: { tab: Tab; choose?: (tab: Tab) => void; children: React.ReactNode }) {
  return (
    <div className="app">
      <div className="lights" aria-hidden="true"><i /><i /><i /></div>
      <p className="app-name" aria-hidden="true">Talkeo</p>
      <div className="app-tabs">
        {(["History", "Settings"] as const).map((name) =>
          choose
            ? <button type="button" key={name} aria-pressed={tab === name} data-spot={name} onClick={() => choose(name)}>{name}</button>
            : <span key={name} data-on={tab === name ? "" : undefined}>{name}</span>)}
      </div>
      <div className="app-page">{children}</div>
    </div>
  );
}

const Again = ({ hidden, play }: { hidden: boolean; play: () => void }) =>
  <button type="button" className="again" data-hidden={hidden ? "" : undefined} disabled={hidden} onClick={play}>Play again</button>;

/** The Wi-Fi goes off, and Talkeo still types. */
export function Offline() {
  const [online, setOnline] = useState(false);
  const { step, ref, play } = useSteps([900, 700, 700, 1500, 500], { 2: "tick", 3: "hum", 4: "hum", 5: "words" }, (n) => { if (n === 0) setOnline(true); if (n === 2) setOnline(false); });
  return (
    <div className="laptop scene-box" ref={ref}>
      <div className="screen">
        <div className="menubar">
          <span>{online ? "Wi-Fi on" : "Wi-Fi off"}</span>
          <button type="button" role="switch" aria-checked={online} aria-label="Wi-Fi" data-spot="wifi" onClick={() => { sound.tick(); setOnline(!online); play(3); }}>
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.3" strokeLinecap="round" aria-hidden="true">
              <g opacity={online ? 1 : 0.35}><path d="M2.5 9.5a14 14 0 0 1 19 0M6 13.3a9 9 0 0 1 12 0M9.4 17a4 4 0 0 1 5.2 0" /><circle cx="12" cy="20" r=".6" fill="currentColor" /></g>
              {!online && <path d="M4 3l16 18" />}
            </svg>
          </button>
        </div>
        <p data-in={step >= 5 ? "" : undefined}>Still works.</p>
        <Bar open={step === 3 || step === 4} />
      </div>
      <div className="base" />
      <Pointer at={step === 1 || step === 2 ? "wifi" : undefined} press={step === 2} />
    </div>
  );
}

const DICTATIONS = [
  ["9:41", "Happy New Year! Call you tomorrow."],
  ["9:26", "Dinner at seven? I’ll book the table."],
  ["9:02", "Running five minutes late, start without me."],
];

/** The history switch: on, the dictations collect; off, nothing new is kept. */
export function HistorySwitch() {
  const [tab, setTab] = useState<Tab>("Settings");
  const [on, setOn] = useState(false);
  const [kept, setKept] = useState(false); // Turning it off does not delete what was kept.
  const turn = (value: boolean) => { setOn(value); if (value) setKept(true); };
  const { step, playing, ref, stop, play } = useSteps([900, 700, 900, 700, 2800, 700, 900, 700], { 2: "tick", 4: "words", 6: "tick", 8: "tick" }, (n) => {
    if (n === 0) { setTab("Settings"); setOn(false); setKept(false); }
    if (n === 2) turn(true);
    if (n === 4) setTab("History");
    if (n === 6) setTab("Settings");
    if (n === 8) setOn(false);
  });
  const spot = playing ? [undefined, "toggle", "toggle", "History", "History", "Settings", "Settings", "toggle", "toggle"][step] : undefined;
  return (
    <div className="scene-box" ref={ref}>
      <AppWindow tab={tab} choose={(next) => { stop(); sound.tick(); setTab(next); }}>
        <div className="pane" data-on={tab === "Settings" ? "" : undefined} inert={tab !== "Settings"}>
          <h3>History</h3>
          <div className="row">
            <div><span id="keep">Keep history for 30 days</span><small>Stays on this Mac, unencrypted, and out of Time Machine.</small></div>
            <button type="button" className="switch" role="switch" aria-checked={on} aria-labelledby="keep" data-spot="toggle" onClick={() => { stop(); sound.tick(); turn(!on); }}><i /></button>
          </div>
          <div className="row" data-dim={on ? undefined : ""}><span>Also keep audio, to listen again</span><span className="switch" aria-hidden="true"><i /></span></div>
        </div>
        <div className="pane" data-on={tab === "History" ? "" : undefined} inert={tab !== "History"}>
          {kept ? (
            <>
              {on ? <h3>Today</h3> : <p className="off">History is off, so new dictations are not kept.</p>}
              <ul>{DICTATIONS.map(([time, text], i) => <li key={time} style={{ "--n": DICTATIONS.length - i } as React.CSSProperties}><time>{time}</time>{text}</li>)}</ul>
            </>
          ) : (
            <div className="none">
              <strong>Find what you said earlier</strong>
              <span>Talkeo can keep your dictations for 30 days. They stay on this Mac.</span>
              <button type="button" onClick={() => { stop(); sound.tick(); turn(true); }}>Keep history</button>
            </div>
          )}
        </div>
      </AppWindow>
      <Pointer at={spot} press={[2, 4, 6, 8].includes(step)} />
      <Again hidden={playing} play={() => play()} />
    </div>
  );
}

const RULE = "you tube => YouTube";

/** A word comes out wrong, gets one line in the dictionary, and comes out right. */
export function Dictionary() {
  const { step, playing, ref, play } = useSteps([700, 1300, 900, 700, 1500, 700, 1300], { 1: "hum", 2: "words", 4: "tick", 6: "hum", 7: "words" });
  const said = step >= 7 ? "YouTube" : "you tube";
  return (
    <div className="scene-box" ref={ref}>
      <p className="sr-only">Talkeo first writes “you tube”. After the line “{RULE}” is added to the dictionary, it writes “YouTube”.</p>
      <div aria-hidden="true">
        <AppWindow tab="Settings">
          <div className="pane" data-on="">
            <h3>Try it here</h3>
            <div className="field"><span data-in={(step >= 2 && step < 6) || step >= 7 ? "" : undefined}>Find me on <b data-right={step >= 7 ? "" : undefined}>{said}</b>.</span></div>
            <h3>Dictionary</h3>
            <div className="field tall" data-spot="dictionary" data-focus={step === 4 || step === 5 ? "" : undefined}>
              <span className="typed" data-in={step >= 5 ? "" : undefined} style={{ "--letters": RULE.length } as React.CSSProperties}>{RULE}</span>
            </div>
            <div className="dock"><Bar open={step === 1 || step === 6} /></div>
          </div>
        </AppWindow>
      </div>
      <Pointer at={playing && (step === 3 || step === 4) ? "dictionary" : undefined} press={step === 4} />
      <Again hidden={playing} play={() => play()} />
    </div>
  );
}

const PERMISSIONS = [["Microphone", "To hear you. Audio never leaves this Mac."], ["Accessibility", "To notice the key and paste anywhere."]];

export function Permissions() {
  const { step, playing, ref, play } = useSteps([900, 700, 900, 700], { 2: "tick", 4: "tick" });
  return (
    <div className="scene-box" ref={ref}>
      <AppWindow tab="Settings">
        <div className="pane" data-on="">
          <h3>Permissions</h3>
          {PERMISSIONS.map(([name, why], i) => (
            <div className="row" key={name}>
              <div><span>{name}</span><small>{why}</small></div>
              <span className="allow" data-spot={name} data-done={step >= i * 2 + 2 ? "" : undefined}>{step >= i * 2 + 2 ? "✓ Allowed" : "Allow"}</span>
            </div>
          ))}
        </div>
      </AppWindow>
      <Pointer at={playing ? [undefined, "Microphone", "Microphone", "Accessibility", "Accessibility"][step] : undefined} press={step === 2 || step === 4} />
      <Again hidden={playing} play={() => play()} />
    </div>
  );
}
