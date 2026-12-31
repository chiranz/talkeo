# Website

[← Roadmap](../../ROADMAP.md) · Milestone 5 · See also [Domain](domain.md)

**Goal:** a small, fast site that explains Talkeo, offers the right download and is honest about permissions.

**First version built, not online yet.** One page in `apps/web`, for installing from source. It does not need the [monorepo move](monorepo-migration.md). The download, privacy and licences pages come with the first signed release.

Preview it with `pnpm install && pnpm dev` in `apps/web`. The recording goes in `apps/web/public/demo.mp4`, with `demo.jpg` as its still. Until then, the page leaves that section out.

## Decisions

| Topic | Decision |
|---|---|
| Host | **Vercel.** It gives each pull request a preview, and can undo a bad deployment quickly. No blocker was found |
| Installers | **GitHub Releases, never Vercel.** Files up to [2 GiB, no bandwidth limit](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases). Fallback: Cloudflare R2 |
| Framework | [Next.js](https://nextjs.org/) with `output: "export"`, so the result is plain files. Everything except the demo must work without JavaScript |
| Domain | `talkeo.chiranjibi.me`, connected in Vercel. See [Domain](domain.md) |

## Pages

| Page | Content | When |
|---|---|---|
| `/` | "Talk instead of typing. Your voice stays on your computer." Download button with system, size and version. A real 15-second recording. What Talkeo does and does not do | Mac launch |
| `/download` | Every file for every system, with checksums | Mac launch |
| `/docs/mac` | Install, permissions, first dictation, starting over | Mac launch |
| `/privacy` | See [Privacy](#privacy) | Mac launch |
| `/licenses` | See [Licences](#licences) | Mac launch |
| `/docs/windows`, `/docs/linux` | Install, permissions, first dictation | With each system |
| `/docs/troubleshooting`, `/verify`, `/changelog` | Problems, checking a download, changes | Later |

Before the first signed Windows release, the home page also needs the [code signing policy](distribution-windows.md#signing) that SignPath asks for.

### Rules for the content

- **Choosing the download.** A browser can tell Mac, Windows and Linux apart. It cannot reliably tell Apple silicon from Intel, or Ubuntu from Fedora. Suggest the likely file, label it "Apple silicon (M1 or later). Not for Intel Macs", and always list the others. Never start a download by itself.
- **Windows and Linux** say "coming soon" until their files exist.
- **Be open before the click.** The Mac app asks for the microphone and, for automatic pasting, one broad permission. On Windows, name the publisher people should see. Never tell people to ignore a warning.
- **Lead with private, small and free.** English only, and no AI rewriting: say both. Quote accuracy or speed only after measuring them.
- No copied logos, invented reviews or fake screenshots.

### Checking a download

```bash
shasum -a 256 -c SHA256SUMS --ignore-missing                       # Mac
sha256sum -c SHA256SUMS --ignore-missing                           # Linux
gh attestation verify Talkeo-mac-arm64.dmg --repo chiranz/talkeo   # any system
```

```powershell
Get-FileHash .\Talkeo-windows-x64-setup.exe    # compare with SHA256SUMS
```

## Vercel setup

**Owner**, once `apps/web` is on `main`:

- [ ] Create a project from `chiranz/talkeo` with these settings:

| Setting | Value |
|---|---|
| Root Directory | `apps/web` |
| Production branch | `main` |
| Include files outside the root directory | Off |
| System environment variables | On. The skip rule below needs them |

- [ ] Opt out of AI model training in the account settings.
- [ ] Create a second project, `talkeo-updates`, for the [update feeds](release-ci.md#update-feeds). It is deployed by the workflow and not connected to Git.
- [ ] [Connect the domain](domain.md#connect-it-to-vercel).

**Agent:** add `apps/web/vercel.json`:

```json
{
  "$schema": "https://openapi.vercel.sh/vercel.json",
  "ignoreCommand": "[ -n \"$VERCEL_GIT_PREVIOUS_SHA\" ] && git diff --quiet \"$VERCEL_GIT_PREVIOUS_SHA\" HEAD -- . || exit 1",
  "redirects": [
    {
      "source": "/download/mac-arm64",
      "destination": "https://github.com/chiranz/talkeo/releases/latest/download/Talkeo-mac-arm64.dmg",
      "statusCode": 302
    }
  ]
}
```

- The redirect keeps links on the project's own domain, while GitHub delivers the file. Add one for each new file. It leads nowhere until the first release is published, so launch the page after that.
- The skip rule avoids a website build when only app code changed. Test it once with a change outside `apps/web` and once inside.
- Change the site through pull requests, and let Vercel publish from `main`. Then the live site always matches the repository. To undo quickly, use [Instant Rollback](https://vercel.com/docs/instant-rollback), then revert the commit as well.
- Keep the repository public. Other rules apply to private ones.

### Limits of the free plan

Vercel's free plan is called [Hobby](https://vercel.com/docs/plans/hobby). Its [limits](https://vercel.com/docs/limits):

| Limit | What it means for Talkeo |
|---|---|
| **Non-commercial use only** | Fine for a free, open source app. Move to Pro ($20 a month) **before** charging money or taking sponsorship. Ask Vercel before adding a donation button |
| **100 GB of transfer a month** | Plenty for pages, but only about 1,800 installers of 55 MB. This is why installers stay on GitHub |
| 1 million requests a month | Roughly 16,600 downloads a month, counting normal page visits (estimate). The feeds count too: one request for each update check |
| The site can be paused at a limit | Move to Pro at about 70% of any limit, and before a big launch if traffic looks high |
| 100 deployments a day | Skipped builds count too, so group pushes from bots |

### If Vercel stops fitting

The site is static, so it can move. **Cloudflare** is the best fallback: [no charge for static files](https://developers.cloudflare.com/workers/static-assets/billing-and-limitations/). Rewrite the redirects and the feed step of the workflow. Installed apps notice nothing, because the feed address is on the project's own domain.

If GitHub Releases stops fitting for installers, [Cloudflare R2](https://developers.cloudflare.com/r2/pricing/) has 10 GB free and charges nothing for downloads. Only the redirects and the feeds would change.

## Licences

Talkeo stays under the MIT licence. Add a `THIRD-PARTY-NOTICES` file to every download, and show the same text on `/licenses`:

- [ ] **Talkeo:** its own MIT licence. The app does not include it today.
- [ ] **[TinyASR](https://github.com/dkaraush/tinyasr):** Apache 2.0. `scripts/build.sh:14` already copies the licence. Add its notice file if there is one. TinyASR was under the GPL until 29 December 2026, so never go back to a version before `ded454fb88`.
- [ ] **YODAS v3**, the engine's training data: credit under CC BY 3.0.
- [ ] **Silero VAD:** MIT.
- [ ] **Rust libraries:** generate the list with [`cargo about`](https://github.com/EmbarkStudios/cargo-about). This includes the libraries inside TinyASR.
- [ ] **Sparkle** on the Mac, **Tauri** on Windows and Linux.

This list is a developer's reading of the licences, not legal advice.

## Privacy

The page has to be true for the version people download. Check each line against the code before publishing.

- Your voice and text never leave your computer. *Do not write "no internet": update checks use it.*
- **Saved:** settings and words. History is off at first. If you turn it on, it is kept for 30 days on your Mac, without extra encryption.
- **What Talkeo can see on a Mac with automatic pasting:** macOS sends it the key presses you make in every app. It acts only on its own keys: the dictation key, Ctrl+⌘+V, and keys such as Space and Esc during a dictation. It does not save or log the others. It also checks what kind of field you are in, whether it is a password field, and the one character before the cursor.
- Your words pass through the clipboard for a moment. In copy mode they stay there until you copy something else.
- The app goes online only to look for updates. You can switch that off.
- Vercel and GitHub see normal web requests when you visit, download or check for updates.
- Problem reports never include dictated text.
- A contact address. **Owner:** choose one, ideally on the new domain.

No tracking in the app. For the site, [Vercel Web Analytics](https://vercel.com/docs/analytics/limits-and-pricing) includes 50,000 free events a month; if it is used, say so on the page. For Windows and Linux, wait until the app has stopped [printing dictated text](distribution-windows.md#work-in-the-app).

## Launch

**Owner**, with an agent for fixes:

1. **Private beta, 1 week.** 5–10 people, at least 3 of them on a clean Mac with macOS 27.3 or later. Goal: 8 of 10 dictate within 3 minutes without help.
2. **Quiet release, 1 week.** Publish, then ship one real update through the updater.
3. **Public posts**, on different days: [Show HN](https://news.ycombinator.com/showhn.html) first, then Reddit (read each group's rules) and X.
4. **[Product Hunt](https://help.producthunt.com/en/articles/17834537-4-build-your-product-page)** a few days later.
5. Smaller posts for the Windows beta and the Linux beta.

Post from your own accounts, answer questions, and keep two or three days free for fixes. Ask for feedback, never for votes.

## Acceptance

- [ ] `pnpm build` passes in CI, and the preview works on a phone and without JavaScript
- [ ] The download link on the live site delivers the published DMG from GitHub
- [ ] The network view shows no installer served by Vercel
- [ ] Every statement on `/privacy` was checked against the released version
- [ ] The page works with a keyboard and a screen reader, in light and dark
- [ ] A commit outside `apps/web` does not build the site
