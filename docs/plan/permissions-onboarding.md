# Permissions and onboarding

[← Roadmap](../../ROADMAP.md) · Milestones 2, 3, 6 and 7

What a new user sees on [macOS](#macos), [Windows](#windows) and [Linux](#linux), and what Talkeo does when access is refused or removed.

**Not built or tested yet.** Behaviour on macOS 27.3 comes from other developers' public reports. That is why the [prototype](#prototype-first) comes first.

## Principles

1. **Explain first, ask second.** One plain screen says why, then the system asks.
2. **Ask for one thing at a time**, when it is useful.
3. **Let people dictate before the big request.** A first sentence that works earns trust.
4. **Notice the change and move on.** No "I've done it" button.
5. **Always have a second way.** If Talkeo cannot paste, it copies. Words are never lost.
6. **Ask for the least.** No screen recording, contacts, full disk or administrator access.
7. **Be honest about broad permissions.** Say what the permission could allow, and what Talkeo does with it.

Avoid "100% secure", "macOS requires this", "just click through the warnings", red badges, countdowns, and pictures that imitate system windows.

---

# macOS

## What Talkeo needs

**Microphone** and **Accessibility**, nothing else. Do not add Input Monitoring: Accessibility already covers the key, and it would add another question.

Accessibility is used for three things:

| Use | Code |
|---|---|
| Notice the dictation key and hold it back | `KeyListener.swift:44-46` |
| Press ⌘V | `Inserter.swift:60` |
| Look at the focused field: its type, whether it is a password field, and the one character before the cursor | `Inserter.swift:103-143` |

To do this, macOS passes Talkeo the key presses from every app. The code acts only on its own keys. A review found nothing that logs or stores the others. Say both halves of this to the user.

### The permission has three names

| macOS | Name in System Settings | What the user does |
|---|---|---|
| 14 to 26 | Accessibility | Turn on a switch |
| 27.0 to 27.2 | Device Control and Data Access | Turn on a switch |
| 27.3 and later | **System & App Protection Override** | Add the app with **+**, choose **Override System Protections**, confirm five notices, enter a password |

Access given before an upgrade stays.

macOS 27.3 also offers **Choose Apps**, which looks milder. [Developers report](https://github.com/TypeWhisper/typewhisper-mac/issues/2054) that it does not work for dictation: the app is told that it is trusted, but gets no key events, and pastes into other apps are dropped without an error. Reports differ on what happens inside the chosen apps. [TidBITS](https://tidbits.com/2026/12/08/macos-27-3-makes-powerful-app-permissions-scarier-and-more-confusing/) describes the new screens.

## Prototype first

**P1 (half a day): a small separate app, signed like the real one.** Run it on macOS 14 or 15, on 26, and on 27.3 or later. Answer:

- Does `NSEvent.addGlobalMonitorForEvents` report the held key (`flagsChanged`) **without** Accessibility? [Apple's documentation](https://developer.apple.com/documentation/appkit/nsevent/addglobalmonitorforevents(matching:handler:)) says that watching keys needs trust. [One project](https://github.com/zachlatta/freeflow/pull/384) relies on it working. Do not build on it before testing.
- With **Choose Apps**: what does `AXIsProcessTrusted()` return, does the event tap start, do key events arrive, does ⌘V arrive?
- Which page does each [settings link](#settings-links) open?
- Does one harmless Accessibility request list the app under **Recently Requested** on 27.3?

If the held key does not work without Accessibility, copy mode uses ways that need no permission: a click on the floating bar, or a normal shortcut such as Control-Option-Space, registered with Carbon's `RegisterEventHotKey`. A local event monitor is enough for the practice step in Talkeo's own window.

**P2 (half a day):** on a clean Mac with 27.3 or later, record every screen from the first request to a working paste. Then correct the texts below.

## First-run flow

**0 Move to Applications → 1 Welcome → 2 Microphone → 3 Try it here → 4 Paste or copy? → 5 Turn on pasting → 6 Test pasting → 7 Ready**

Step 0 appears only when the app was opened from the disk image or from Downloads. People who choose copy skip steps 5 and 6. If the app is closed halfway, it resumes at the same step.

| Step | Text | Buttons |
|---|---|---|
| **0** | **Move Talkeo to Applications?** It needs to live there to update itself and keep its permissions. | Move and reopen |
| **1** | **Talk instead of typing.** Hold a key, speak, let go. Your voice never leaves this Mac. No account. Open source. | Get started |
| **2** | **First, let Talkeo hear you.** It listens only during a dictation. Sound is turned into text here and then discarded, unless you choose to keep recordings. While it listens, macOS shows an orange dot. | Continue, then the macOS question appears |
| **3** | **Say something.** Hold {key} and say "Hello, this is my first dictation." Or click to talk. *Afterwards:* That's it. It never left this Mac. | After 5 silent seconds: a link to Sound settings |
| **4** | **How should your words arrive?** | **Paste for me.** Needs one more permission. Your words appear where the cursor is, in any app. / **Copy, and I'll paste.** No more permissions. Press ⌘V where you want them. |
| **5** | See below | Show me how / Stay with copy and paste |
| **6** | **Test pasting.** Open Notes, click in a note, hold {key} and speak. | Offer another key if a known app also uses Fn. Reuse `permissions.wisprIsRunning` (`Settings.swift:63, 72`), as `MainWindow.swift:112` does |
| **7** | **You're ready.** Hold {key} in any app. | ☐ Open at login ☐ Keep a history (both unchecked) |

Step 4 recommends **Paste for me**. Its choice can be changed at any time in Settings.

**Text for step 5:**

> **Turn on pasting**
>
> To paste for you, Talkeo needs **{name on this macOS}**. macOS uses one broad permission for pressing keys in other apps. It would let an app control your Mac, so only give it to apps you trust.
>
> Talkeo uses it to notice your dictation key, press ⌘V, and check that you're in a text field and not a password field. It also looks at the one character before the cursor. macOS passes Talkeo your key presses in every app; it acts only on its own shortcuts and does not save what you type. It takes no screenshots and does not read your documents.

**Extra steps on macOS 27.3 and later:**

> 1. Click **+** and pick Talkeo. Look under Recently Requested.
> 2. Choose **Override System Protections**. With "Choose Apps", macOS doesn't pass on the key, so pasting stays off.
> 3. Read and confirm each notice, then enter your password.
>
> macOS will show several warnings. They describe what the permission allows, not something Talkeo has done.

Also explain the new menu bar indicator, here and in the Mac help page. macOS 27.3 [shows one](https://tidbits.com/2026/12/08/macos-27-3-makes-powerful-app-permissions-scarier-and-more-confusing/) when an app has recently used this permission to control another app. Suggested text:

> macOS may show a small number in the menu bar. It counts apps that recently used this permission. It does not mean Talkeo is listening: that is the orange dot.

**Microphone question.** Replace the text at `Resources/Info.plist:13` with:

> Talkeo turns your speech into text on this Mac. It listens only during a dictation, and the audio never leaves this Mac.

## Detecting changes

`Settings.swift:60-76` keeps the permissions as yes/no values, and `Dictation.swift:57` refuses to start until all are granted. Replace them with states:

```swift
enum MicrophoneState  { case notAsked, granted, denied, restricted }
enum ControlState     { case none, chosenAppsOnly, full }
enum KeyListenerState { case off, passive, active, failed }
```

- **Recording** needs only the microphone. **Pasting** is ready only when control is `full` *and* the key listener is `active`. Do not trust the yes/no answer from macOS alone.
- `KeyListener.start()` returns without an error when macOS refuses the event tap (`KeyListener.swift:53`). Report `failed` instead.
- Check every 0.3–0.5 seconds during setup, every second otherwise, and whenever the app becomes active. The microphone answer arrives directly from macOS; `askForMicrophone` (`Settings.swift:78-84`) ignores it today.
- When access arrives, show a tick for half a second, bring Talkeo forward once, and go to the next step.
- **Ask once per screen.** `askForAccessibility` (`Settings.swift:86-89`) shows Apple's prompt and opens System Settings at the same moment, so two windows compete. Up to 27.2, do one or the other. On 27.3, make one harmless Accessibility request and then open Settings (**unverified**, see P1).
- **Offer a relaunch only when stuck.** If the listener has not started 5–10 seconds after access was given: *"macOS has said yes, but Talkeo hasn't noticed. Reopening usually fixes this."* **[Quit and reopen]**

### Settings links

| Page | Link |
|---|---|
| Microphone | `x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone` |
| Accessibility | `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility` |
| Accessibility, newer form | `x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility` |
| Sound | `x-apple.systempreferences:com.apple.Sound-Settings.extension` |
| Keyboard | `x-apple.systempreferences:com.apple.Keyboard-Settings.extension` |
| Login items | `SMAppService.openSystemSettingsLoginItems()` |

Apple does not document the `x-apple` links. On 27.x they may open the wrong page and still report success. Always show the path in words too: "System Settings → Privacy & Security → …".

## When access is missing or lost

| Situation | What Talkeo does and says |
|---|---|
| Microphone refused | "The microphone is off. Turn it on in System Settings, and this page will continue by itself." |
| Microphone blocked by an administrator | "This Mac blocks the microphone. Ask whoever manages this Mac." |
| Microphone turned off later | Floating bar: "Microphone is off. Click to fix." |
| Pasting never allowed | Copy mode. Mention pasting once, after about five dictations, then stop |
| Pasting access removed | "Automatic pasting is off. Your words are now copied." |
| Removed during a dictation | Finish it: "Copied. Click a text box, then press ⌘V." |
| **Choose Apps** picked | "Almost there: only some apps are allowed." Ask the user to click −, then add Talkeo again |
| Key listener failed | "Automatic pasting needs a restart." |
| Access given again | Go back to pasting, quietly |

The menu shows the current state in one line. To start over for support: `tccutil reset Accessibility <bundle-id>`.

**macOS ties permissions to the app's signature.** A Developer ID with a fixed bundle ID should keep them across updates. This must be proven with a real update before launch. Changing the bundle ID after launch makes everyone start again. Notarization neither grants a permission nor shortens these steps.

Apple has announced an [entitlement for assistive apps](https://developer.apple.com/news/?id=oqng0zjk). Apply when it opens, but do not plan around it.

## Work packages

About 9 days, estimated.

| Part | Files | Days |
|---|---|---|
| **P1** Prototype of key and paste methods | Separate small app | 0.5 |
| **P2** Record the 27.3 screens, finish the texts | This document | 0.5 |
| **P3** States, checks, names, links | `Settings.swift`, `KeyListener.swift` | 1 |
| **P4** Copy mode with the microphone only | `Dictation.swift:57`, `Inserter.swift` | 1.5 |
| **P5** First-run window | New `OnboardingWindow.swift`; `AppDelegate.swift:50-57, 84` | 2.5 |
| **P6** Refusal and removal | `MainWindow.swift:127-129, 163-174`, `AppDelegate.swift` | 1 |
| **P7** Automated tests, VoiceOver | `Tests/` | 1 |
| **P8** Manual checks | Signed build | 1 |

Keep the rules that turn permission states into a mode and a message in `TalkeoCore`, without system calls, so that P7 can test every row of the table above.

### Manual checks on a signed build

CI cannot approve privacy permissions, so these need real Macs.

- [ ] Clean install, copy mode only
- [ ] Refuse the microphone, then allow it
- [ ] Full access, dictate into Notes and a browser
- [ ] Pick **Choose Apps**, then recover
- [ ] Remove access while idle, and during a dictation
- [ ] Update from version N to N+1: both permissions stay
- [ ] Open from the disk image and from Downloads
- [ ] Upgrade macOS 26 to 27.3 with access already given
- [ ] Switch from a source build to the released app
- [ ] VoiceOver, a non-US layout, an external keyboard, a password field

---

# Windows

Windows has no permission for keys or pasting, so setup is short.

1. **Welcome and microphone.** Show a live level meter and a list of microphones. Record for real to know whether access works; the registry is only a hint (see below). If it is blocked: *"Windows has microphone access turned off for desktop apps. Turn on **Let desktop apps access your microphone**."* **[Open Microphone Settings]** opens `ms-settings:privacy-microphone`. Continue when sound arrives.
2. **Try the key.** Hold Right Ctrl and speak into a box in the window. Offer F8, F9 or Scroll Lock.
3. **Finish.** "Start with Windows" is unchecked.

| Situation | What Talkeo does and says |
|---|---|
| Microphone access removed later | The bar says so and links to the same settings page. No relaunch |
| The window belongs to an app that runs as administrator | "This window is protected by Windows. Your text was copied." |
| Password field | Do not paste |

Never ask people to run Talkeo as administrator. `docs/troubleshooting.md` suggests it today; change that when copy mode exists.

Microsoft is [testing](https://techcommunity.microsoft.com/blog/windows-itpro-blog/giving-you-more-control-over-camera-microphone-and-location/4559374) separate microphone questions for desktop apps, where unsigned apps are marked "Unsigned". Check this again before release.

**Registry hint.** These keys are known from the community, not a documented Microsoft API, and can change. Use them only to choose a better message, never to decide that the microphone works:

- `HKCU\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone`
- the same key with `\NonPackaged`, for desktop apps

A `Value` of `Deny` suggests that access is off. If a key is missing or says anything else, rely on the recording.

**In the code:** `microphone.rs:19-35` opens only the default device. Add a choice of device, a sound level and errors that say what went wrong. `main.rs:36-44` prints errors to the console and exits. Show them in a window instead.

---

# Linux

1. **Microphone test**, with a level meter and a button for the sound settings: `gnome-control-center sound` on GNOME, `systemsettings kcm_pulseaudio` on KDE.
2. **X11:** go straight to "Try it". No permission is needed.
3. **Wayland shortcut.** *"Wayland protects your keyboard from background apps. Approve Talkeo's shortcut in the next system window."* Then the desktop asks.
4. **Wayland pasting.** *"To paste your words into other apps, Talkeo asks to control the keyboard. It uses this only to press Paste."* Then the desktop asks. **[Just copy my words]** is always there.
5. **Try it.** Show the key the desktop actually assigned, which may not be the suggested one.

| Situation | What Talkeo does |
|---|---|
| A portal says yes | Go on at once |
| A portal says no | Copy mode, without asking again by itself |
| The desktop has no shortcut portal | Offer the tray button, or a command the user can bind to a key |
| A saved grant stops working | Explain that first, then ask again |

**In the code:** `connect()` in `app.rs:157-168` fails when `wayland.rs` finds no access, and the app exits. Start in copy mode instead. Add the portal as another `Paster` (`keyboard.rs:16-20`) next to `WaylandPaster` (`wayland.rs:106-117`). See [Linux distribution](distribution-linux.md#wayland).

---

## What other apps do

From their public documentation, not from testing them.

| App | Worth copying | Worth avoiding |
|---|---|---|
| [Wispr Flow](https://docs.wisprflow.ai/articles/3152211871-setup-guide) | Notices changes, resumes setup, tests microphone and key; [own guide for 27.3](https://docs.wisprflow.ai/articles/5675575363-set-up-wispr-flow-on-macos-27-3) | No way on until everything is granted |
| [Superwhisper](https://superwhisper.com/docs/get-started/quickstart) | One short reason for each request, live waveform | – |
| [MacWhisper](https://docs.macwhisper.com/article/14-how-to-use-the-dictation-feature) | Asks at the moment of use; warns against **Choose Apps** | – |
| [Raycast](https://manual.raycast.com/troubleshooting) | Uses the right permission name for each macOS version | – |
| [Rectangle](https://github.com/rxhanson/Rectangle) | One small window that checks often and closes itself | – |
| [Espanso](https://espanso.org/docs/install/linux/), Linux | Separate packages and instructions for X11 and Wayland | On Wayland, a capability that by its own warning lets it read and write any file |
| [Loom](https://support.atlassian.com/loom/) | – | Asks for everything at once, with a relaunch |

## Sources

[macOS 27.3 release notes](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes) · [Apple on the override permission](https://support.apple.com/en-us/149699) · [Resetting access](https://developer.apple.com/documentation/xcode/resetting-access-to-protected-resources-in-macos) · [Signing requirements, TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements) · 27.3 reports from [FreeFlow](https://github.com/zachlatta/freeflow/issues/380), [VoiceInk](https://github.com/Beingpax/VoiceInk/issues/1089) and [Muesli](https://github.com/Muesli-HQ/muesli/issues/873)
