import { existsSync } from "node:fs";
import { join } from "node:path";
import { HoldToTalk } from "./hold-to-talk";

const REPO = "https://github.com/chiranz/talkeo";

const SYSTEMS = [
  {
    id: "mac",
    name: "Mac",
    needs: "Apple silicon (M1 or later) with macOS 14 or later. Not for Intel Macs.",
    where: "Paste into Terminal",
    code: `git clone ${REPO} ~/talkeo\ncd ~/talkeo\n./setup.sh\nopen -a Talkeo`,
    then: "Then allow the microphone, and give Talkeo the permission it needs to notice the key and paste.",
    link: { href: `${REPO}#mac`, label: "Permission steps for your macOS version" },
  },
  {
    id: "windows",
    name: "Windows",
    needs: "Install git first. Setup asks before it installs anything else it needs.",
    where: "Paste into PowerShell",
    code: `git clone ${REPO} talkeo\ncd talkeo\npowershell -ExecutionPolicy Bypass -File setup.ps1`,
    then: "Open Talkeo from the Start menu and keep its window open. Hold Right Ctrl to talk.",
    link: { href: `${REPO}/blob/main/docs/troubleshooting.md`, label: "If something is wrong" },
  },
  {
    id: "linux",
    name: "Linux",
    needs: "Works on X11. On Wayland, setup asks to add you to the input group and explains the risk.",
    where: "Paste into a terminal",
    code: `git clone ${REPO} talkeo\ncd talkeo\n./setup.sh`,
    then: "Open Talkeo from your apps and keep its window open. Hold Right Ctrl to talk.",
    link: { href: `${REPO}/blob/main/docs/troubleshooting.md`, label: "If something is wrong" },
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
        <span className="name">Talkeo</span>
        <a href={REPO}>GitHub</a>
      </header>

      <main>
        <section className="hero wrap">
          <div className="pitch">
            <h1>Hold a key. Talk. Let&nbsp;go.</h1>
            <div>
              <p>
                Your words appear where the cursor is, in any app. Talkeo is free and open source, and your voice never
                leaves your computer.
              </p>
              <a className="button" href="#install">Install from source</a>
            </div>
          </div>
          <HoldToTalk />
        </section>

        <Video />

        <section className="wrap split">
          <h2>It stays on your computer</h2>
          <div className="prose">
            <p>
              Setup downloads a speech model once. After that Talkeo works with the network off. There is no account and
              no server to send your voice to.
            </p>
            <p>
              Sound is turned into text and then discarded. On the Mac you can choose to keep a history. It is off until
              you turn it on.
            </p>
          </div>
        </section>

        <section className="wrap split">
          <h2>Teach it your words</h2>
          <div className="prose">
            <p>Names and jargon go in a plain list. One line is a word to listen for, or a correction to make.</p>
            <dl className="words">
              <div><dt>you say</dt><dd>next js</dd></div>
              <div><dt>it writes</dt><dd>Next.js</dd></div>
            </dl>
          </div>
        </section>

        <section className="wrap split">
          <h2>Before you install</h2>
          <ul className="prose limits">
            <li><strong>English only.</strong></li>
            <li><strong>It writes what you said.</strong> No AI rewrites your sentences.</li>
            <li><strong>You build it yourself for now.</strong> The setup script does the work. There is no ready-made download yet.</li>
            <li>
              <strong>The Mac app needs a broad permission.</strong> It would let an app read what you type and control your
              Mac. Talkeo uses it to notice the key, look at the text field you are in, and paste. You can{" "}
              <a href={REPO}>read the code</a>.
            </li>
            <li><strong>On Windows and Linux, don’t dictate passwords.</strong> Talkeo can’t recognise password fields there.</li>
          </ul>
        </section>

        <section className="wrap install" id="install">
          <h2>Install from source</h2>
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
                  <figcaption>{system.where}</figcaption>
                  <pre tabIndex={0}><code>{system.code}</code></pre>
                </figure>
                <p>{system.then} <a href={system.link.href}>{system.link.label}</a></p>
              </div>
            ))}
          </div>
        </section>
      </main>

      <footer className="wrap foot">
        <p>
          Built by <a href="https://chiranjibi.me">Chiranjibi</a>, who wanted an open alternative to paid dictation apps
          such as Wispr Flow. Talkeo is not connected to them.
        </p>
        <p>
          <a href={`${REPO}/blob/main/LICENSE`}>MIT license</a>. Made possible by{" "}
          <a href="https://github.com/dkaraush/tinyasr">TinyASR</a>, from Telegram.
        </p>
      </footer>
    </>
  );
}
