# macOS distribution

[← Roadmap](../../ROADMAP.md) · Milestones 3 and 4 · See also [Permissions and onboarding](permissions-onboarding.md) and [Release CI](release-ci.md)

**Goal:** people download a DMG, drag Talkeo to Applications and get updates by themselves. No Terminal, no developer tools.

**Not built yet.** Nothing here has been signed, notarized or tested on a real Mac.

## Decisions

| Topic | Decision |
|---|---|
| App | Keep the native Swift app. No Xcode project is needed: SwiftPM and a script are enough |
| Download | A signed and notarized DMG from GitHub Releases |
| Updates | [Sparkle 2](https://sparkle-project.org/documentation/), with the feed on the project's own domain |
| Macs | Apple silicon, macOS 14 or later. Test on 14 or 15, on 26 and on the newest 27.x |
| Models | Inside the app. About 40–50 MB to download (estimate), and it works offline at once |
| Bundle ID | Permanent, on a domain the owner controls, for example `me.chiranjibi.talkeo`. **Not settled** |
| Mac App Store | No. See [below](#why-not-the-mac-app-store) |

macOS 27 [does not run on Intel Macs](https://www.macrumors.com/2026/06/03/macos-27-wont-run-on-these-macs/), and the build script makes only arm64 code (`scripts/build-engine.sh:10`). Intel would add 1–2 days, plus testing for every release.

## What must change in the app

Do these before strangers install it.

| Problem | Where | Fix |
|---|---|---|
| Text can be lost without a word: the app reports "pasted" and restores the old clipboard even if the paste was dropped | `Inserter.swift:51-65` | Paste only when control is full and the listener runs. Otherwise copy, say so, and leave the text on the clipboard |
| The key listener gives up without an error if macOS refuses it | `KeyListener.swift:53` | Report a failed state and show it |
| Personal words in the starter dictionary, such as "Darjeeling" and "postguzz => Postgres" | `Settings.swift:23-28` | Replace them with neutral examples. Do not change the dictionaries people already have |
| Copied text can reach other Apple devices through Universal Clipboard | `Inserter.swift:46-49` | `NSPasteboard.general.prepareForNewContents(with: .currentHostOnly)` before writing. Check `ClipboardSwap.swift:12-24` for the same problem |
| Licence notices are incomplete | `scripts/build.sh:14` | Ship `THIRD-PARTY-NOTICES`. See [Licences](website.md#licences) |
| The menu has no About, Check for Updates or Report a Problem | `AppDelegate.swift` | Add them. A report never contains dictated text |

macOS does not confirm that a paste arrived, so "pasted" can only mean "sent with full access". Keep the last text easy to get back: Ctrl+⌘+V already pastes it again.

## Release build

Add `scripts/release.sh` beside `scripts/build.sh`, so that people who build from source are not affected. Move the shared part (`build.sh:7-14`) into a function that both use.

1. Build the engine and the app, as today.
2. Write the release bundle ID, version and build number into the **copied** `Info.plist`. The version comes from the tag. The build number must rise with every release.
3. Add `CFBundleDisplayName`, `NSHumanReadableCopyright`, `LSApplicationCategoryType` (`public.app-category.productivity`) and the Sparkle keys.
4. Copy in the notices and `Sparkle.framework`.
5. Sign, notarize and staple the app. Then do the same with the DMG.

**Keep `local.talkeo` for source builds.** macOS then sees two different apps, and a local build cannot disturb the permissions of the released one. `setup.sh:51` already refuses to replace an app with another bundle ID.

People who move from a source build keep their history, because its folder is named after the app (`~/Library/Application Support/Talkeo`). Their settings belong to `local.talkeo`. **Import those once, at the first start.** The first-run flow must still ask for both permissions again.

### Signing

**Owner first:**

- An individual Apple account shows a legal name to users. An organization needs a legal entity and a D-U-N-S number. Choose now: changing the team later changes the app's identity and can cost users their permissions.
- Only the Account Holder can create a [Developer ID Application](https://developer.apple.com/help/account/create-certificates/create-developer-id-certificates/) certificate. Keep the certificate **and its private key** offline as well.

Create `Resources/Talkeo.entitlements` with **one** entry, [`com.apple.security.device.audio-input`](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.audio-input). Without it, the Hardened Runtime can block the microphone in the notarized app, although local builds work. Do not add the sandbox, JIT or library validation exceptions.

Sign from the inside out: Sparkle's parts, then Sparkle, then the app.

```bash
ID="Developer ID Application: … (TEAMID)"
APP=build/Talkeo.app
S="$APP/Contents/Frameworks/Sparkle.framework"
# Talkeo is not sandboxed, so Sparkle's XPC services can go.
rm -rf "$S/XPCServices" "$S/Versions/B/XPCServices"
codesign -f -s "$ID" -o runtime --timestamp "$S/Versions/B/Autoupdate"
codesign -f -s "$ID" -o runtime --timestamp "$S/Versions/B/Updater.app"
codesign -f -s "$ID" -o runtime --timestamp "$S"
codesign -f -s "$ID" -o runtime --timestamp --entitlements Resources/Talkeo.entitlements "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
```

Do not use `--deep` *for signing*; [Sparkle advises against it](https://sparkle-project.org/documentation/sandboxing/). TinyASR is linked into the program, so it needs no signature of its own.

### Notarization and DMG

Notarize twice, so that the app also opens offline after it is copied out of the DMG.

```bash
AUTH=(--key key.p8 --key-id "$KEY_ID" --issuer "$ISSUER")
ditto -c -k --keepParent "$APP" build/app.zip
xcrun notarytool submit build/app.zip "${AUTH[@]}" --wait
xcrun stapler staple "$APP"

DMG=build/Talkeo-mac-arm64.dmg
mkdir -p build/dmg && cp -R "$APP" build/dmg/ && ln -s /Applications build/dmg/Applications
hdiutil create -volname Talkeo -srcfolder build/dmg -format UDZO -ov "$DMG"
codesign -s "$ID" --timestamp "$DMG"
xcrun notarytool submit "$DMG" "${AUTH[@]}" --wait
xcrun stapler staple "$DMG"

spctl -a -vv "$APP"                                              # accepted, Notarized Developer ID
spctl -a -t open --context context:primary-signature -vv "$DMG"  # the same
```

- For releases by hand, `--keychain-profile talkeo` can replace the key options.
- If Apple refuses a file, `xcrun notarytool log <id>` gives the reasons.
- [`create-dmg`](https://github.com/create-dmg/create-dmg) can add a background and icon positions. `hdiutil` is enough to start.
- At the first start, people still see one [question](https://support.apple.com/en-us/102445) about an app downloaded from the internet. Notarization does not shorten the permission steps.

## Updates

Dictation depends on macOS behaviour that changed as recently as 27.3. Without an updater, users would be stuck with a broken version.

- Pin Sparkle to an exact version. `build.sh` puts the app together by hand, so also copy `Sparkle.framework` into `Contents/Frameworks` and add the run path when linking: `swift build … -Xlinker -rpath -Xlinker @executable_path/../Frameworks` (**unverified**).
- `release.sh` writes `SUFeedURL` and `SUPublicEDKey` into the copied `Info.plist`. Source builds get neither.
- Leave Sparkle out of source builds, for example with a build flag. Its library checks may fail with ad hoc signing (**unverified**), and source builds should not update to a different app.
- `SUFeedURL` is `https://updates.<domain>/appcast.xml`. **Never a GitHub or `vercel.app` address:** installed apps keep asking it.
- Create the update key once. The public half goes into `SUPublicEDKey`. **Keep an offline copy of the private half.** Losing it can end updates for everyone.
- People can switch update checks off. The question about automatic checks must not interrupt the first run.
- This is Talkeo's first network connection. Change "works offline" where needed to "your voice and text never leave this Mac". See [Privacy](website.md#privacy).

**Release gate:** update a real installed copy from version N to N+1 and confirm that both permissions survive.

## Homebrew

Start with a separate tap repository: `brew install --cask chiranz/tap/talkeo`.

The [official list](https://docs.brew.sh/Package-Acceptance-Policy) wants a repository at least 30 days old with 30 forks, 30 watchers or 75 stars. When the author submits it, the numbers are 90, 90 or 225.

## Why not the Mac App Store

[Guideline 2.4.5](https://developer.apple.com/app-store/review/guidelines/) requires the App Sandbox, and allows updates only through the store. Talkeo's main job is to work inside other apps:

| What Talkeo does | How |
|---|---|
| Notices the key in any app and holds it back | `CGEvent.tapCreate` |
| Presses ⌘V in the app in use | `CGEvent.post` |
| Checks for a text or password field | `AXUIElement` |

All three rely on Accessibility. In 2026 Apple [rejected an update of WhisperPad](https://mjtsai.com/blog/2026/06/03/whisperpad-rejected-from-the-mac-app-store/), a similar app, over this use. [Whisper Notes](https://whispernotes.app/blog/why-whisper-notes-left-mac-app-store) left the store. Some similar apps are approved, so the outcome is hard to predict. A sandboxed, copy-only edition could be a second product later.

## Acceptance

- [ ] `codesign --verify --deep --strict` and both `spctl` checks pass
- [ ] `codesign -d --entitlements - Talkeo.app` shows the microphone entry and no other
- [ ] A copy downloaded with a browser works on a clean Mac with 27.3 or later, offline too
- [ ] All [manual checks](permissions-onboarding.md#manual-checks-on-a-signed-build) pass
- [ ] The update from N to N+1 keeps both permissions
- [ ] `./setup.sh` still builds and installs `local.talkeo`

## Sources

[Notarizing Mac software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) · [Custom notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) · [Apple Developer Program](https://developer.apple.com/programs/enroll/) · [Signing requirements, TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)
