import { existsSync } from "node:fs";
import { join } from "node:path";
import { Copy } from "./copy";
import { HoldToTalk } from "./hold-to-talk";
import { Meme } from "./meme";
import { SoundSwitch } from "./sound";
import { Steps } from "./steps";
import { Dictionary, HistorySwitch, Offline, Permissions } from "./walkthrough";

const REPO = "https://github.com/chiranz/talkeo";

const SYSTEMS = [
  {
    id: "mac",
    name: "Mac",
    needs: "Apple silicon (M1 or later) with macOS 14 or later. Not for Intel Macs.",
    where: "Paste into Terminal",
    code: `git clone ${REPO} ~/talkeo\ncd ~/talkeo\n./setup.sh\nopen -a Talkeo`,
    then: <>Then allow{" "}
      <Steps id="mac-steps" words="two permissions">
        <strong>Microphone</strong>
        <span>In Talkeo, click <b>Allow</b>.</span>
        <strong>Key and paste, macOS 27.3 or later</strong>
        <span role="list">
          <span role="listitem"><span>Open <b>System Settings</b> › <b>Privacy &amp; Security</b> › <b>System &amp; App Protection Override</b></span></span>
          <span role="listitem"><span>Click <b>+</b> and add <b>Talkeo</b></span></span>
          <span role="listitem"><span>Pick <b>Override System Protections</b> (or <b>Bypass</b>), not <s>Choose Apps</s></span></span>
        </span>
        <strong>Key and paste, older macOS</strong>
        <span>In Talkeo, click <b>Allow</b> next to Accessibility, then switch Talkeo on.</span>
      </Steps>.</>,
  },
  {
    id: "windows",
    name: "Windows",
    needs: "Install git first. Setup asks before it adds anything else.",
    where: "Paste into PowerShell",
    code: `git clone ${REPO} talkeo\ncd talkeo\npowershell -ExecutionPolicy Bypass -File setup.ps1`,
    then: <>Then{" "}
      <Steps id="windows-steps" words="open Talkeo">
        <span role="list">
          <span role="listitem"><span>Open <b>Talkeo</b> from the <b>Start menu</b></span></span>
          <span role="listitem"><span>Keep its window open</span></span>
          <span role="listitem"><span>Click into any text field, hold <b>Right Ctrl</b>, talk, let go</span></span>
        </span>
        <strong>It hears nothing?</strong>
        <span>In <b>Settings</b> › <b>Privacy &amp; security</b> › <b>Microphone</b>, turn on <b>Let desktop apps access your microphone</b>.</span>
        <span><a href={`${REPO}/blob/main/docs/troubleshooting.md`}>Other problems</a></span>
      </Steps> and hold Right Ctrl.</>,
  },
  {
    id: "linux",
    name: "Linux",
    needs: "X11 or Wayland. On Wayland, setup asks for one extra permission.",
    where: "Paste into a terminal",
    code: `git clone ${REPO} talkeo\ncd talkeo\n./setup.sh`,
    then: <>Then{" "}
      <Steps id="linux-steps" words="open Talkeo">
        <span role="list">
          <span role="listitem"><span>If setup says so, log out and in again</span></span>
          <span role="listitem"><span>Open <b>Talkeo</b> from your apps</span></span>
          <span role="listitem"><span>Keep its window open</span></span>
          <span role="listitem"><span>Click into any text field, hold <b>Right Ctrl</b>, talk, let go</span></span>
        </span>
        <strong>On Wayland</strong>
        <span>Setup asks to add you to the <b>input</b> group, so Talkeo can see the key. Other programs you run could then read your keys too.</span>
        <span><a href={`${REPO}/blob/main/docs/troubleshooting.md`}>Other problems</a></span>
      </Steps> and hold Right Ctrl.</>,
  },
];

function Video() {
  if (existsSync(join(process.cwd(), "public/demo.mp4"))) {
    return (
      <section className="wrap">
        <video
          className="video"
          src="/demo.mp4"
          poster="/demo.jpg"
          width={1920}
          height={1080}
          controls
          playsInline
          preload="none"
          aria-label="Talkeo typing three spoken sentences into a message. The words are shown on screen."
        />
        <p className="video-note">Talkeo typed these words at real speed, into a message box made for the video. The voice is Kokoro, an open-source voice model.</p>
      </section>
    );
  }
  // Only while developing: visitors never see an empty frame.
  if (process.env.NODE_ENV === "production") return null;
  return (
    <section className="wrap">
      <div className="video missing">Save the recording as apps/web/public/demo.mp4. Until then this section is left out of the live page.</div>
    </section>
  );
}

export default function Page() {
  return (
    <>
      <header className="top wrap">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <span className="name"><img src="/icon.svg" alt="" width={32} height={32} />Talkeo</span>
        <div><SoundSwitch /><a href={REPO}>GitHub</a></div>
      </header>

      <main>
        <section className="hero wrap">
          <HoldToTalk />
          <div className="pitch">
            <p>Talkeo types what you say, in any app. Free, open source, and offline after setup.</p>
            <div>
              <a className="button" href="#install"><span aria-hidden="true" />Build from source</a>
              <small>Mac, Windows and Linux. No ready-made download yet.</small>
            </div>
          </div>
          <p className="demo-note" id="demo-note">
            The key plays an example. It never uses your microphone. On Windows and Linux, the key is Right Ctrl.
          </p>
        </section>

        <Video />

        <Meme />

        <section className="wrap tour">
          <div>
            <h2>Your voice stays here.</h2>
            <p>No account. No server. After setup, no internet.</p>
          </div>
          <Offline />
        </section>

        <section className="wrap tour">
          <div>
            <h2>Keep it, or don’t.</h2>
            <p>On the Mac, history is off until you turn it on.</p>
          </div>
          <HistorySwitch />
        </section>

        <section className="wrap tour">
          <div>
            <h2>Teach it your words.</h2>
            <p>One line fixes a word for good.</p>
          </div>
          <Dictionary />
        </section>

        <section className="wrap tour">
          <div>
            <h2>Two permissions.</h2>
            <p>
              On the Mac, the second is a broad one: it lets an app read what you type and control your Mac. Talkeo uses it
              to notice the key, look at the text field you are in, and paste. <a href={REPO}>Read the code</a>.
            </p>
          </div>
          <Permissions />
        </section>

        <section className="wrap know">
          <h2>Good to know.</h2>
          <ul>
            <li>English only.</li>
            <li>No AI rewrites your words.</li>
            <li>On Windows and Linux, don’t dictate passwords. Talkeo can’t recognise password fields there.</li>
          </ul>
        </section>

        <section className="wrap install" id="install">
          <h2>Build it yourself.</h2>
          <p>Paste this. The setup script does the work.</p>
          <div className="systems">
            {SYSTEMS.map(({ id, name }, i) => (
              <input key={id} type="radio" name="system" id={id} aria-label={name} defaultChecked={i === 0} />
            ))}
            <div className="tabs" aria-hidden="true">
              {SYSTEMS.map(({ id, name }) => <label key={id} htmlFor={id}>{name}</label>)}
            </div>
            {SYSTEMS.map((system) => (
              <div className="system" data-system={system.id} key={system.id}>
                <p>{system.needs}</p>
                <figure>
                  <figcaption>{system.where} <Copy text={system.code} /></figcaption>
                  <pre><code>{system.code}</code></pre>
                </figure>
                <p className="soft">{system.then}</p>
              </div>
            ))}
          </div>
        </section>
      </main>

      <footer className="wrap foot">
        <p>
          Built by <a href="https://chiranjibi.me">Chiranjibi</a>. Made possible by{" "}
          <a href="https://github.com/dkaraush/tinyasr">TinyASR</a>, from Telegram. <a href={`${REPO}/blob/main/LICENSE`}>MIT license</a>.
        </p>
      </footer>
    </>
  );
}
