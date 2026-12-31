# Windows distribution

[← Roadmap](../../ROADMAP.md) · Milestone 6 · See also [Permissions and onboarding](permissions-onboarding.md#windows) and [Release CI](release-ci.md)

**Goal:** a normal Windows app with a tray icon, installed without an administrator password.

**Today** the app is a console program built from source with `setup.ps1`. None of the plan below is built. The interface depends on a prototype.

## Decisions

| Topic | Decision |
|---|---|
| App | Tauri 2 around the existing Rust code in `desktop/`, **after a prototype** |
| First installer | NSIS, per user, x64: `Talkeo-windows-x64-setup.exe` |
| Models | Inside the installer |
| Updates | Tauri's updater, with a signed `latest.json` |
| Signing | A labelled unsigned beta first, then SignPath. Certum is the paid fallback |
| Later | winget, Microsoft Store, MSI if companies ask, Windows on ARM |

**Why Tauri:** it reuses the working code and brings an installer and an updater. [Electron's global shortcut](https://www.electronjs.org/docs/latest/api/global-shortcut) reports no key release, so holding a key would still need native code, with a much larger download. Rewriting the Mac app in Tauri would replace the most finished part of the project.

## The two-day gate

Build a throwaway prototype. Continue with Tauri only if all three work:

1. On Windows 11, the floating bar never takes the focus from the app being typed in.
2. On Linux with an NVIDIA card, the window appears. A known workaround is [`WEBKIT_DISABLE_DMABUF_RENDERER=1`](https://v2.tauri.app/develop/debug/linux-graphics/).
3. The key, recording and pasting keep working when the window is closed.

If not, use [Slint](https://slint.dev/pricing), and check its licence terms first. Then the installer and updater have to be built separately. Write the result here.

## Structure

```text
apps/desktop/
  core/   key, microphone, speech, words, pasting. No Tauri in here
  app/    Tauri: tray, floating bar, windows, updater
```

Keeping Tauri out of `core/` makes the interface replaceable. The rules for the key and the words exist in Swift (`Hotkey.swift`, `WordList.swift`) and in Rust (`hotkey.rs`, `words.rs`). Give both the same test cases, from one shared file, so that they behave alike.

## Work in the app

| Part | Plan |
|---|---|
| **Privacy** | `App::insert` prints every dictated sentence (`app.rs:360, 362`). Stop that. When pasting fails, copy the text instead. The end-to-end tests wait for the lines "is running" and "listening", so keep those or change the tests too |
| **Key** | Keep Right Ctrl and [`rdev`](https://crates.io/crates/rdev) at first (`keyboard.rs:22-56`). Its last stable release is from June 2023, and it cannot hide the key from other apps. Be ready to replace it with a small direct keyboard hook |
| **Pasting** | Clipboard plus Ctrl+V, as now. The text is already kept out of the Windows clipboard history (`keyboard.rs:113-121`) |
| **Password fields** | Not recognised today. Check the focused field with UI Automation, and do not paste into a password field |
| **Administrator windows** | Windows does not let a normal app paste there. Copy the text and say so. **Never ask people to run Talkeo as administrator** |
| **Microphone** | A choice of device and a level meter. Open the device again when the default changes. Today only the default is used (`microphone.rs:19-35`) |
| **Windows** | Settings, words, history, first run. History is off at first, as on the Mac |

`docs/troubleshooting.md` tells people to run Talkeo as administrator when it does nothing in one app. Change that when the copy fallback exists.

## Installer

| Type | For | Against | Verdict |
|---|---|---|---|
| **NSIS** | Installs for one user without an administrator password. Works with Tauri's updater and winget | Needs its own signature and must earn SmartScreen's trust | **First** |
| **MSI** | Company IT prefers it | Usually asks for an administrator | Later, if asked |
| **MSIX** | The Microsoft Store signs it, so no SmartScreen warning | Needs `runFullTrust` and extra Store review. Whether the key hook and pasting work is **untested** | Second channel, after a prototype |

People who used `setup.ps1` have a copy in `%LOCALAPPDATA%\Programs\Talkeo`, and settings in `%APPDATA%\talkeo`. Install over the first or remove it, so that two copies never run. Keep reading the second.

## Signing

| Route | Cost | Notes |
|---|---|---|
| Unsigned beta | $0 | Start here, clearly labelled. Windows warns, and each version starts without reputation |
| [SignPath Foundation](https://signpath.org/terms.html) | $0 | **Apply after the first beta.** See below |
| [Certum open source](https://shop.certum.eu/open-source-code-signing-on-simplysign.html) | about €49 | Fallback in the owner's own name. Check first which [documents](https://support.certum.eu/en/code-signing-required-documents/) are accepted and whether CI can sign |
| [Microsoft Store](https://learn.microsoft.com/en-us/windows/apps/publish/partner-center/open-a-developer-account) | $0 for individuals | Best with MSIX. An `.exe` or MSI needs its own certificate even there |
| [Microsoft Artifact Signing](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart) | – | **Not an option:** it is not available in India, for people or for organizations |

**What SignPath requires:**

- The project must **already be released** in the form that is to be signed. That is why an unsigned beta comes first.
- A code signing policy that credits SignPath on the home page, a privacy policy, and two-step login.
- Update checks that can be switched off.
- Each signing request is approved by hand. The workflow in [Release CI](release-ci.md) makes two for each release.
- The publisher that people see is "SignPath Foundation". Acceptance is not guaranteed.

**Signing does not end the SmartScreen warning at once.** [Microsoft says](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation) that reputation grows with time and downloads, and that expensive EV certificates no longer skip this. Choose one signing identity and keep it. On the website, name the publisher people should see, and never tell them to ignore a warning.

The uninstaller is made while packing and may stay unsigned with SignPath (**unverified**). Test it with Smart App Control on.

## Updates

- Use the [Tauri updater](https://v2.tauri.app/plugin/updater/) with its small progress window. The feed is `https://updates.<domain>/latest.json`.
- Tauri's update signature covers the finished installer, so create it **after** Windows signing.
- Keep an offline copy of the update key.
- Switch the updater off in a Store version. The Store updates apps itself.
- Submit to [winget](https://learn.microsoft.com/en-us/windows/package-manager/package/repository) when the installer is stable. A signature is not required there.

## Acceptance

- [ ] Installs, updates and uninstalls on clean Windows 10 and 11 without an administrator password
- [ ] The floating bar never takes the focus
- [ ] Dictation works in a browser, an editor and a chat app. An administrator window gets a copy and a message
- [ ] Nothing is pasted into a password field
- [ ] No dictated text in any log or console
- [ ] The unsigned beta is clearly labelled. The signed release shows **Valid** for the program and the installer
- [ ] Update from version N to N+1 works
