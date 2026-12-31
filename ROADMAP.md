# Roadmap

How Talkeo gets from "build it yourself" to signed downloads for Mac, Windows and Linux, a website and automatic updates. It is written so that a coding agent can take one task at a time.

**Status, 31 December 2026:** this is a plan. No release, installer, signature or updater exists yet. A first website is in `apps/web`, not online. Prices, limits and other companies' rules were checked on that date and can change.

## The plan in short

1. Ship a signed Mac app first. Then Windows, then Linux as a beta.
2. Keep the Mac app in Swift. For Windows and Linux, put [Tauri 2](https://v2.tauri.app/) around the existing Rust code, if a two-day prototype passes.
3. Keep both apps and the website in this one repository.
4. Host the website on Vercel and the installers on GitHub Releases.
5. Test the Mac permissions before building around them. They are the largest risk.

## Plan documents

| Document | What it covers |
|---|---|
| [Monorepo migration](docs/plan/monorepo-migration.md) | Moving the code into `apps/`, with exact commands and path fixes |
| [Permissions and onboarding](docs/plan/permissions-onboarding.md) | First run on macOS, Windows and Linux, and what happens when access is lost |
| [macOS distribution](docs/plan/distribution-macos.md) | Signing, notarization, DMG, Sparkle, Homebrew |
| [Windows distribution](docs/plan/distribution-windows.md) | Tauri, installer, signing, updates |
| [Linux distribution](docs/plan/distribution-linux.md) | X11, Wayland, packages, updates |
| [Release CI](docs/plan/release-ci.md) | Release workflow, secrets, update feeds |
| [Website](docs/plan/website.md) | Pages, Vercel, licences, privacy, launch |
| [Domain](docs/plan/domain.md) | Which domain, what it costs, how to connect it |

## Rules for a coding agent

- Take the milestones in order, and one unchecked task at a time. Read the linked document first.
- **Owner** tasks need money, identity, private keys, real devices or a public action. Do not attempt them or work around them. If one blocks you, say which.
- One pull request per task or small group of tasks. Tick the box in the same pull request, only when the acceptance criteria are met. Say what you could not test.
- Paths and line numbers are those of commit `e449940`, before the monorepo move. After milestone 1, `Sources/…` is `apps/macos/Sources/…` and `desktop/…` is `apps/desktop/…`. Search for the symbol if a line has moved.
- **Prototype** and **unverified** mean nobody has shown that it works. Test it before building on it, and update the document with the result.
- Never commit secrets, certificates or private keys. Never publish a release, move a tag or change a published bundle ID.
- Dictated text must never reach a log, a problem report or a server.
- Update `README.md` and `docs/troubleshooting.md` when a change makes them wrong.

## Effort

Estimates in focused developer days. An agent shortens the coding, but not testing on real machines, approvals or the beta.

| Part | Full plan | Leaner first version |
|---|---|---|
| Mac, with its web page and launch | 22 | 13–14 |
| Shared CI and full website | 6 | Within the platform work |
| Windows | 20 | 15–20 together with Linux |
| Linux | 11 | Included above |
| **Total** | **about 59** | **about 30–35** |

To save time, make the first run simpler, start with a one-page site and make the first releases by hand. Never cut notarization, the microphone entitlement, the updater, or the test on a clean Mac with macOS 27.3 or later.

Fixed costs are about $111 a year: Apple at $99 and a domain at about $12. Optional: about €49 for a Windows certificate, and $20 a month for Vercel Pro if Talkeo starts to earn money.

---

## Milestone 0: Decide and enrol

Can run beside milestones 1 and 2. Names and identities are hard to change after the first release.

**Owner**

- [ ] Search for trademarks. The name stays "Talkeo", decided on 31 December 2026, unless the search finds a conflict. See [Check the name first](docs/plan/domain.md#check-the-name-first).
- [x] Choose the domain: `talkeo.chiranjibi.me`. See [Domain](docs/plan/domain.md).
- [ ] Fix the permanent bundle ID on that domain, for example `me.chiranjibi.talkeo`.
- [ ] Choose an individual or organization account and enrol in the [Apple Developer Program](https://developer.apple.com/programs/enroll/).
- [ ] Turn on two-step login for GitHub, Vercel and the domain registrar.
- [ ] Decide whether Talkeo stays free. This decides whether the free Vercel plan is allowed. See [Limits of the free plan](docs/plan/website.md#limits-of-the-free-plan).

**Done when**

- The name, domain and bundle ID are written into [Domain](docs/plan/domain.md) and are no longer marked as open.
- The Apple account is active.

## Milestone 1: Monorepo

**Ready to start.** The one condition was that the rename to Talkeo is on `main`. It is, at `e449940`, and CI passed there. Do this before starting Tauri or the release workflow, so nothing moves twice.

**Agent** · [Monorepo migration](docs/plan/monorepo-migration.md)

- [ ] Commit 1: move the files, and nothing else.
- [ ] Commit 2: fix every path in the [path table](docs/plan/monorepo-migration.md#commit-2-fix-the-paths).
- [ ] Open the pull request and get all four CI jobs green.

**Owner**

- [ ] On a real Mac, run `./setup.sh` from the branch and dictate one sentence.
- [ ] Merge with a **merge commit**, not a squash.

**Done when**

- Commit 1 contains only exact renames, and `git log --follow` shows the old history of a moved file.
- All four CI jobs pass, and the search for old paths finds nothing that needs changing.
- The install commands in the README work unchanged.

## Milestone 2: Mac permission prototype

Decides how copy mode works. Do not build the first-run window before this is done.

**Agent**

- [ ] Write the small P1 prototype and a results table to fill in. See [Prototype first](docs/plan/permissions-onboarding.md#prototype-first).

**Owner** (needs real Macs)

- [ ] Run it on macOS 14 or 15, on 26, and on 27.3 or later.
- [ ] Record every permission screen on a clean Mac with 27.3 or later (P2).

**Done when**

- For each macOS version it is written down whether the held key works without Accessibility, what **Choose Apps** blocks, and which page each settings link opens.
- One way to start a dictation in copy mode is chosen.
- [Permissions and onboarding](docs/plan/permissions-onboarding.md) is updated with the results.

## Milestone 3: Mac app ready for strangers

**Agent: fixes** · [What must change in the app](docs/plan/distribution-macos.md#what-must-change-in-the-app)

- [ ] Remove the personal words from the starter dictionary.
- [ ] Never lose text: do not report "pasted" or restore the old clipboard when access is missing.
- [ ] Report a key listener that could not start.
- [ ] Keep copied text on this Mac, out of Universal Clipboard.
- [ ] Add About, Check for Updates and Report a Problem to the menu.

**Agent: first run** · [Permissions and onboarding](docs/plan/permissions-onboarding.md)

- [ ] P3: permission states, checks, names per macOS version, settings links.
- [ ] P4: copy mode, which needs only the microphone.
- [ ] P5: the first-run window.
- [ ] P6: refusal, removal and recovery.
- [ ] P7: automated tests and VoiceOver labels.

**Done when**

- A new user can dictate a sentence with only the microphone allowed.
- Every row of the [lost access table](docs/plan/permissions-onboarding.md#when-access-is-missing-or-lost) behaves as written, and no case loses text.
- A stopped setup resumes at the same step.
- The Mac tests pass, with new ones for the permission states.

## Milestone 4: Signed Mac release

**Owner**

- [ ] Create the Developer ID Application certificate. Keep a copy of it and its private key offline.
- [ ] Create a notarization key.
- [ ] Create the Sparkle update key and keep a copy offline.

**Agent** · [macOS distribution](docs/plan/distribution-macos.md)

- [ ] Add `scripts/release.sh`: version, bundle ID, entitlement, notices, signing, notarization, DMG.
- [ ] Add `THIRD-PARTY-NOTICES`. See [Licences](docs/plan/website.md#licences).
- [ ] Import settings from source builds.
- [ ] Add Sparkle, pinned to an exact version.
- [ ] Add the Mac part of the release and feed workflows. See [Release CI](docs/plan/release-ci.md).

**Owner**

- [ ] Make one release by hand and test it on a clean Mac.
- [ ] Create the protected environments with their [secrets and variables](docs/plan/release-ci.md#secrets-and-variables), the `v*` tag rule and immutable releases on GitHub.
- [ ] Set up `updates.<domain>`. See [Update feeds](docs/plan/release-ci.md#update-feeds).
- [ ] Run the [manual checks](docs/plan/permissions-onboarding.md#manual-checks-on-a-signed-build) on the signed build (P8).

**Done when**

- `spctl` reports **accepted** and **Notarized Developer ID** for the app and the DMG.
- On a clean Mac with macOS 27.3 or later, the downloaded DMG installs, records and pastes.
- A real update from version N to N+1 keeps both permissions.
- `setup.sh` still works for people who build from source.

## Milestone 5: Website and Mac launch

**Agent** · [Website](docs/plan/website.md)

- [ ] Add `apps/web` with the home, download, Mac help, privacy and licences pages.
- [ ] Add `vercel.json`, the website job in its own `web.yml`, and the path filters. See [Pull request 2](docs/plan/monorepo-migration.md#pull-request-2-make-room-for-the-website).
- [ ] Mark Windows and Linux "coming soon".
- [ ] Change the README so that the download comes first and building from source second.

**Owner**

- [ ] Create the Vercel project from `apps/web` and connect the domain.
- [ ] Record a real dictation for the home page.
- [ ] Run the private beta, publish quietly, ship one real update, then post in public. See [Launch](docs/plan/website.md#launch).
- [ ] Create the Homebrew tap.

**Done when**

- The site works without JavaScript and on a phone, and the download link delivers the published DMG.
- No installer is served by Vercel.
- 8 of 10 beta testers dictate within 3 minutes without help. At least 3 of them used a clean Mac with macOS 27.3 or later.

## Milestone 6: Windows

**Agent** · [Windows distribution](docs/plan/distribution-windows.md)

- [ ] Build the two-day Tauri prototype. See [The two-day gate](docs/plan/distribution-windows.md#the-two-day-gate).

**Owner**

- [ ] Run it on Windows 11 and on Linux with an NVIDIA card, then choose Tauri or Slint.

**Agent**

- [ ] Split the Rust code into `core/` and `app/`. Share test cases with the Swift app.
- [ ] Stop printing dictated text.
- [ ] Build the tray icon, floating bar, settings, words, history and [first run](docs/plan/permissions-onboarding.md#windows).
- [ ] Handle password fields, administrator windows and the choice of microphone.
- [ ] Add the NSIS installer, the updater and the Windows release jobs.

**Owner**

- [ ] Publish an unsigned beta with a clear label.
- [ ] After that beta, apply to SignPath. Look into Certum and the Microsoft Store at the same time.
- [ ] Test on clean Windows 10 and Windows 11, once with Smart App Control on.

**Done when**

- All three gate checks passed, or Slint was chosen, and the result is written down.
- The installer needs no administrator password. The app updates from version N to N+1.
- Dictated text appears in no log or console.
- `Get-AuthenticodeSignature` reports **Valid** for the program and the installer of the first signed release.

## Milestone 7: Linux beta

**Agent** · [Linux distribution](docs/plan/distribution-linux.md)

- [ ] Start in copy mode when access is missing, instead of exiting.
- [ ] Add the GlobalShortcuts and RemoteDesktop portals.
- [ ] Build the [first run](docs/plan/permissions-onboarding.md#linux).
- [ ] Build `.deb`, `.rpm` and AppImage for x64 and ARM.
- [ ] Help existing users undo the `input` group setup.

**Owner or testers**

- [ ] Test on GNOME, KDE, and one of Hyprland or Sway, with Intel or AMD and with NVIDIA graphics.
- [ ] Publish it as a beta.

**Done when**

- A new user on Wayland can dictate without joining the `input` group: by pasting where the desktop allows it, by copying everywhere else.
- Refusing a portal leads to copy mode, not to an error.
- Each package installs and starts on a clean system, and the test table is filled in.

## Later, if people ask

About 1–3 days each.

- [ ] winget, once the Windows installer is stable
- [ ] Microsoft Store with MSIX, after a prototype
- [ ] Flathub, after the portals work
- [ ] AUR and package repositories for `.deb` and `.rpm`
- [ ] Windows on ARM
- [ ] The official Homebrew list
- [ ] Intel Macs

## Open questions

**For the owner**

| Question | Suggested answer |
|---|---|
| Is "Talkeo" safe to use? Other voice products have the name | Search for trademarks before buying anything |
| Which domain and bundle ID? | `talkeo.chiranjibi.me` and `me.chiranjibi.talkeo` |
| Individual or organization Apple account? | Individual is simpler, but shows a legal name to users |
| Which choice is preselected, paste or copy? | Paste, if the prototype shows no surprise |
| Is Fn the right default key on the Mac? | Yes. Offer another when it conflicts |
| Free, donations or paid? | Decide before choosing the Vercel plan |
| Is English only acceptable at launch? | Yes, if the site says so clearly |
| Which contact address goes on the privacy page? | One on the new domain |

**For testing**

- Can a held key work in copy mode without Accessibility?
- What exactly does **Choose Apps** block on macOS 27.3?
- Do both permissions survive a Sparkle update?
- Do Tauri's floating bar and window behave on Windows 11 and on Linux with NVIDIA?
- Does a Microsoft Store package allow the key hook and pasting?
- Can Certum verify the owner's documents and sign from CI?
