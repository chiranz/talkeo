# Monorepo migration

[← Roadmap](../../ROADMAP.md) · Milestone 1

Move both apps into `apps/` and make room for the website.

**The condition is met, so this can start.** The move was waiting for the rename to Talkeo to reach `main`. It is there, at `e449940`. On 31 December 2026 all four CI jobs had passed on that commit, no pull request was open, and the two other branches were already merged. Check these three points again just before you start.

**What was tested:** the move commands below were tried on a clone of `e449940`, and Git saw every change as an exact rename. The path fixes, builds and tests have not been run.

## Target layout

```text
talkeo/
  apps/
    macos/        Package.swift, Sources, Tests, Resources, Vendor (not in git)
    desktop/      Cargo.toml, src, end-to-end      (later core/ and app/)
    web/          package.json, vercel.json, src   (pull request 2)
  scripts/        shared build and release scripts
  docs/
  Vendor/         engine and models, fetched and not in git
  .github/workflows/
  setup.sh  setup.ps1  README.md  ROADMAP.md  LICENSE
```

- `setup.sh` and `setup.ps1` stay at the top, so the README commands do not change.
- Each part keeps its own tool: SwiftPM, Cargo, pnpm. No Turborepo and no root workspace. There is only one JavaScript project, so they would speed up nothing.
- No `packages/` folder yet. The key and word rules exist twice, in Swift and in Rust, and a shared folder would not merge them.
- When the Rust app is split, put the Cargo workspace in `apps/desktop`, not at the root.

## Pull request 1: move the apps

### Commit 1: only moves

Changing nothing else in this commit keeps the history of each file.

```bash
git switch -c monorepo
mkdir -p apps/macos/Tests
git mv Package.swift Sources Resources apps/macos/
git mv Tests/TalkeoCoreTests Tests/TalkeoTests apps/macos/Tests/
git mv desktop apps/desktop
git mv Tests/end-to-end apps/desktop/end-to-end
git diff --cached -M100% --name-status | grep -v '^R100'   # must print nothing
git commit -m "Move the apps into apps/"
```

This commit does not build by itself. That is expected.

### Commit 2: fix the paths

Line numbers are from `e449940`.

| File | Lines | Change |
|---|---|---|
| `scripts/build.sh` | 6 | `apps/macos/Vendor/CTinyASR.xcframework/COMMIT` |
| `scripts/build.sh` | 7, 10 | `swift build --package-path apps/macos …` |
| `scripts/build.sh` | 11, 12 | `apps/macos/Resources/…` |
| `scripts/build-engine.sh` | 2, 13 | Framework goes to `apps/macos/Vendor/CTinyASR.xcframework` |
| `scripts/build-engine.sh` | 18 | `apps/macos/Resources/CTinyASR-Info.plist` |
| `scripts/make-icon.swift` | 1, 49 | `apps/macos/Resources/…` |
| `setup.sh` | 132, 138 | `apps/desktop/…` |
| `setup.ps1` | 114, 118 | `apps/desktop/…` |
| `apps/desktop/Cargo.toml` | 13 | `../../Vendor/tinyasr` |
| `apps/desktop/src/speech.rs` | 126 | `/../../Vendor/Models` |
| `apps/desktop/src/speech.rs` | 134 | `/../macos/Tests/TalkeoCoreTests/Fixtures/dictation.wav` |
| `apps/macos/Tests/TalkeoCoreTests/TextTests.swift` | 91–92 | Go up five folders instead of three to reach `Vendor/Models` |
| `apps/desktop/end-to-end/linux.sh` | 5 | `cd "$(dirname "$0")/../../.."` |
| `apps/desktop/end-to-end/linux.sh` | 7 | `apps/macos/Tests/TalkeoCoreTests/…` |
| `apps/desktop/end-to-end/windows.ps1` | 4 | `"$PSScriptRoot/../../.."` |
| `apps/desktop/end-to-end/windows.ps1` | 8 | `apps\macos\Tests\TalkeoCoreTests\…` |
| `.github/workflows/ci.yml` | 17, 28 | `apps/desktop/Cargo.toml` |
| `.github/workflows/ci.yml` | 18, 31 | `apps/macos/Tests/TalkeoCoreTests/…` |
| `.github/workflows/ci.yml` | 21, 36 | `apps/desktop/end-to-end/…` |
| `.github/workflows/ci.yml` | 44 | `swift test --package-path apps/macos` |
| `docs/development.md` | 5–7 | New folders and commands |

No change is needed in `Package.swift` (its paths move with it), `scripts/common.sh`, `window.ps1`, `.gitignore` (its patterns match at any depth), `Cargo.lock` or the README install commands. Installed copies of Talkeo are not affected.

### Check

Look for old paths that were missed. Every remaining hit should be prose, or a path inside its own app folder:

```bash
git grep -nE '(^|[^a-z/])(desktop|Tests|Resources|Sources)[/\\]'
git log --follow --oneline -- apps/macos/Sources/Talkeo/Inserter.swift
```

Then:

- [ ] All four CI jobs pass: Linux x64, Linux ARM, Windows, Mac.
- [ ] **Owner:** on a real Mac, `./setup.sh` works and one sentence can be dictated.

**Merge with a merge commit, not a squash.** A squash mixes the moves with the edits, and Git may then lose track of files.

To undo it: `git revert -m 1 <merge commit>`.

A fresh clone is the simplest way to continue afterwards. In an old clone, the ignored folders `desktop/target/`, `.build/` and `Vendor/CTinyASR.xcframework` stay behind. They are harmless and can be deleted.

## Pull request 2: make room for the website

- [ ] Add `apps/web`. See [Website](website.md).
- [ ] Add `node_modules/`, `.vercel/`, `.astro/` and `dist/` to `.gitignore`.
- [ ] In `ci.yml`, skip the app tests when only the website or the docs changed, with `paths-ignore: ['apps/web/**', 'docs/**', '*.md']`. Add `branches: ['**']` to `push`, so that a release tag does not start the same tests twice.
- [ ] Add the website job in **its own file**, `.github/workflows/web.yml`, started by `paths: ['apps/web/**', '.github/workflows/web.yml']`. Inside `ci.yml` it would never run for website changes, because `paths-ignore` skips that whole workflow. The job runs `pnpm install --frozen-lockfile && pnpm build` in `apps/web`. Vercel previews of outside contributions need approval, so CI has to build the site too.

If these checks become required for merging, use a job-level `if` instead of `paths` and `paths-ignore`. A workflow that is skipped as a whole leaves its required check [waiting forever](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/collaborating-on-repositories-with-code-quality-features/troubleshooting-required-status-checks).

## Versions and tags

- One version for all apps. The tag `v1.2.3` must match the version in `Info.plist`, `Cargo.toml` and later `tauri.conf.json`.
- The website has no version. It goes live with each merge to `main`.
- GitHub's `latest` download link covers the whole repository. **Release every supported system together.** A release with only Windows files would break the Mac download link.
- Never move a published tag.
- Release notes list only app changes: `git log v1.1.0..v1.2.0 -- apps/macos apps/desktop scripts`. The [release workflow](release-ci.md#scripts-to-write-in-scriptsrelease) does this.

## Sources

[Cargo workspaces](https://doc.rust-lang.org/cargo/reference/workspaces.html) · [Swift package layout](https://docs.swift.org/package-manager/PackageDescription/PackageDescription.html) · [Vercel monorepos](https://vercel.com/docs/monorepos) · [Linking to releases](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases)
