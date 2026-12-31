# Talkeo

Voice typing for Mac, Windows and Linux. Hold a key, talk, let go, and your words appear where the cursor is.

It is free and works offline: your voice never leaves your computer. English only.

## Install

### Mac

You need an Apple Silicon Mac (M1 or newer) with macOS 14 or later.

**1. Download and build.** Paste this into Terminal. If macOS offers to install its command line tools, accept, then paste it again.

```sh
git clone https://github.com/chiranz/talkeo ~/talkeo
cd ~/talkeo
./setup.sh
open -a Talkeo
```

Talkeo is now in your Applications, so you can also open it from Spotlight.

**2. Allow the microphone.** Click **Allow** next to Microphone in the Talkeo window.

**3. Let Talkeo see the key and paste.** On macOS 27.3 or later:

1. Open **System Settings > Privacy & Security > System & App Protection Override**.
2. Click **+** and choose **Talkeo** in Applications.
3. Choose **Override System Protections** (it may say **Bypass**), not **Choose Apps**.
4. Check that the line under Talkeo says **Control your entire Mac and all apps**.

On older versions, click **Allow** next to Accessibility in the Talkeo window and switch Talkeo on.

This is a broad permission: it lets an app read what you type and control your Mac. Talkeo uses it to notice the key, look at the text field you are in, and paste. You can remove it in the same place.

**4. Try it.** Click into any text field, hold **Fn**, talk, and let go. If nothing happens, quit and reopen Talkeo.

### Windows

Install [git](https://git-scm.com/downloads), then paste this into PowerShell:

```powershell
git clone https://github.com/chiranz/talkeo talkeo
cd talkeo
powershell -ExecutionPolicy Bypass -File setup.ps1
```

Then open **Talkeo** from the Start menu. It runs in a small window: keep it open while you use Talkeo.

### Linux

```sh
git clone https://github.com/chiranz/talkeo talkeo
cd talkeo
./setup.sh
```

Then open **Talkeo** from your apps. It runs in a terminal window: keep it open while you use Talkeo. If setup tells you to log out and in again, do that first.

## Use

| | Mac | Windows and Linux |
|---|---|---|
| Talk, let go to insert | Hold Fn | Hold Right Ctrl |
| Talk without holding, press again to insert | Double-tap Fn | Double-tap Right Ctrl |
| Cancel | Esc | Esc |
| Paste the last text again | Ctrl + Cmd + V | – |
| Use another key | Talkeo window | [Run one command](docs/troubleshooting.md#use-another-key-on-windows-or-linux) |

On Windows and Linux, do not dictate into password fields: Talkeo cannot recognise them there.

**Names it gets wrong?** Add them to the dictionary, one per line. `TypeScript` is a word to listen for; `next js => Next.js` replaces one with the other. On the Mac it is in the Talkeo window; on Windows and Linux, Talkeo prints where the file is when it starts.

**History (Mac).** Turn it on in the Talkeo window to find earlier dictations: click one to copy it. You can also keep the audio and listen again. It is off until you turn it on, stays on your Mac, and is deleted after 30 days.

Talkeo also learns from it: choose **Fix a Word…** in a dictation's ⋯ menu, correct the text, and it offers to remember the word. What it learned is in the dictionary, where you can remove it.

## Roadmap

Ready-made downloads, automatic updates and a website are planned, for the Mac first. The [roadmap](ROADMAP.md) has the steps. The plans behind them:

- [Monorepo migration](docs/plan/monorepo-migration.md)
- [Permissions and onboarding](docs/plan/permissions-onboarding.md)
- [macOS distribution](docs/plan/distribution-macos.md)
- [Windows distribution](docs/plan/distribution-windows.md)
- [Linux distribution](docs/plan/distribution-linux.md)
- [Release CI](docs/plan/release-ci.md)
- [Website](docs/plan/website.md)
- [Domain](docs/plan/domain.md)

## More

- [If something is wrong](docs/troubleshooting.md)
- [Development](docs/development.md)

Talkeo was called TinyFlow before. If you installed it under that name, see [Moving from TinyFlow](docs/troubleshooting.md#moving-from-tinyflow).

Talkeo is under the [MIT license](LICENSE). Speech recognition is by [TinyASR](https://github.com/dkaraush/tinyasr), under the Apache 2.0 license. The other companies' logos in `apps/web/logos` belong to their owners and are not covered by these licenses.
