# Release CI

[← Roadmap](../../ROADMAP.md) · Milestones 4, 6 and 7

How a tag becomes signed downloads and an update for installed apps.

**Proposal only.** The release workflows and `scripts/release/` do not exist. `.github/workflows/ci.yml` only runs tests. Move to the [monorepo](monorepo-migration.md) first, and start with the Mac jobs.

## Flow

1. The owner pushes the tag `v1.2.3`.
2. Check: the commit is on `main`, and all version numbers match the tag.
3. Run the normal tests.
4. Build for each system, **without secrets**.
5. Sign the Mac and Windows files in protected environments. The owner approves.
6. Create a **draft** release with checksums and attestations.
7. The owner tests the draft and publishes it.
8. Only then do the update feeds change.

## Runners and files

| System | Runner | Files |
|---|---|---|
| Mac, Apple silicon | `macos-26` | `Talkeo-mac-arm64.dmg` |
| Windows x64 | `windows-2025` | `Talkeo-windows-x64-setup.exe` |
| Linux x64 | `ubuntu-24.04` with `debian:12` | `Talkeo-linux-x64.AppImage`, `.deb`, `.rpm` |
| Linux ARM | `ubuntu-24.04-arm` with `debian:12` | `Talkeo-linux-arm64.AppImage`, `.deb`, `.rpm` |

[Standard runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) are free for public repositories. Do not use `ubuntu-22.04`: GitHub [removes it in April 2027](https://github.com/actions/runner-images/issues/14254). File names have no version, so download links never change.

## Example: `release.yml`

**This is an example. It has never run.** It shows the Mac release. The scripts it names have to be written, and `ci.yml` needs a `workflow_call:` trigger.

```yaml
name: Release
on:
  push:
    tags: ['v*']
permissions:
  contents: read
concurrency:
  group: release

jobs:
  check:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: { fetch-depth: 0, persist-credentials: false }
      - run: git merge-base --is-ancestor "$GITHUB_SHA" origin/main
      - run: scripts/release/check-version.sh "${GITHUB_REF_NAME#v}"

  test:
    needs: check
    uses: ./.github/workflows/ci.yml

  # No secrets here: this job compiles third-party code.
  build:
    needs: test
    strategy:
      matrix:
        include:
          - { name: mac-arm64, os: macos-26 }
          # Later: windows-x64 on windows-2025, and linux-x64 and linux-arm64 in debian:12
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: { persist-credentials: false }
      - run: scripts/release/build.sh "${{ matrix.name }}"
      - uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with: { name: 'unsigned-${{ matrix.name }}', path: out/, if-no-files-found: error }

  sign-mac:
    needs: build
    runs-on: macos-26
    environment: sign-mac
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: { persist-credentials: false }
      - uses: actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333 # v8.0.2
        with: { name: unsigned-mac-arm64, path: in }
      - run: scripts/release/sign-mac.sh in out
        env:
          DEVELOPER_ID_P12: ${{ secrets.DEVELOPER_ID_P12 }}
          P12_PASSWORD: ${{ secrets.P12_PASSWORD }}
          NOTARY_KEY: ${{ secrets.NOTARY_KEY }}
          NOTARY_KEY_ID: ${{ secrets.NOTARY_KEY_ID }}
          NOTARY_ISSUER: ${{ secrets.NOTARY_ISSUER }}
      - if: always()
        run: scripts/release/remove-keychain.sh
      - uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with: { name: final-mac-arm64, path: out/, if-no-files-found: error }

  draft:
    needs: sign-mac # later also the Windows and Linux jobs
    runs-on: macos-26 # Sparkle's tools need macOS
    environment: update-keys
    permissions:
      contents: write
      id-token: write
      attestations: write
      artifact-metadata: write
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: { fetch-depth: 0, persist-credentials: false } # the notes need the history
      - uses: actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333 # v8.0.2
        with: { pattern: 'final-*', path: dist, merge-multiple: true }
      - run: scripts/release/check-files.sh dist # fails if a file is missing or extra
      - run: scripts/release/make-feeds.sh dist "$GITHUB_REF_NAME"
        env:
          SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}
      - run: cd dist && shasum -a 256 * > ../SHA256SUMS && mv ../SHA256SUMS .
      - uses: actions/attest@1e69f48acb82d1966a394da916b4c1698aa569d6 # v4.2.2
        with: { subject-path: 'dist/*' }
      - run: scripts/release/write-notes.sh "$GITHUB_REF_NAME" > notes.md
      - run: gh release create "$GITHUB_REF_NAME" dist/* --draft --verify-tag --notes-file notes.md
        env: { GH_TOKEN: '${{ github.token }}' }
```

### Scripts to write, in `scripts/release/`

| Script | Job |
|---|---|
| `check-version.sh` | The tag, `Info.plist`, `Cargo.toml` and later `tauri.conf.json` agree |
| `build.sh` | Fetches the pinned engine and builds into `out/`. Packs the Mac app as `.tar`, because uploads lose file permissions |
| `sign-mac.sh` | Temporary keychain, then the steps in [macOS distribution](distribution-macos.md#signing) |
| `remove-keychain.sh` | Removes that keychain, also after a failure |
| `check-files.sh` | Compares the folder with the exact list of expected files |
| `make-feeds.sh` | Installs a pinned Sparkle and writes `appcast.xml` with [`generate_appcast`](https://sparkle-project.org/documentation/publishing/). Later signs the Windows installer and AppImages for the Tauri updater and writes `latest.json` |
| `write-notes.sh` | Lists the changes since the previous `v*` tag, only from `apps/macos`, `apps/desktop` and `scripts`, so that website changes stay out. Must also work for the first release, which has no previous tag. The owner edits the draft before publishing |
| `write-site-files.sh` | Prepares the folder for the feed website and writes `downloads.json` |

The build downloads a pinned TinyASR version (`scripts/tinyasr-commit.txt`). Keep a mirror or cache of that exact version, so that a release does not depend on another repository being online.

## Update feeds

Installed apps ask `https://updates.<domain>` for `appcast.xml` (Mac) and `latest.json` (Windows and AppImage). The website reads `downloads.json` for file sizes and the version.

Use a second small Vercel project, `talkeo-updates`, so that website changes can never break updates. **Example, never run:**

```yaml
name: Update feeds
on:
  release:
    types: [published]
  workflow_dispatch: # repeat a failed run, or point back to an older version
    inputs:
      tag: { description: 'Release tag', required: true }
permissions:
  contents: read
concurrency:
  group: feeds
jobs:
  feeds:
    if: ${{ !github.event.release.prerelease }}
    runs-on: ubuntu-24.04
    environment: website
    env:
      TAG: ${{ inputs.tag || github.event.release.tag_name }}
      GH_TOKEN: ${{ github.token }}
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: { persist-credentials: false }
      - run: gh release download "$TAG" --dir dist
      - run: cd dist && sha256sum --check SHA256SUMS
      - run: scripts/release/write-site-files.sh dist "$TAG" updates
      - run: npx --yes "vercel@$VERCEL_CLI" deploy updates --prod --yes --token "$VERCEL_TOKEN"
        env:
          VERCEL_CLI: ${{ vars.VERCEL_CLI_VERSION }} # an exact version
          VERCEL_TOKEN: ${{ secrets.VERCEL_TOKEN }}
          VERCEL_ORG_ID: ${{ vars.VERCEL_ORG_ID }}
          VERCEL_PROJECT_ID: ${{ vars.VERCEL_UPDATES_PROJECT_ID }}
```

**If a release is bad:** run this workflow with the previous tag to stop the spread. Then publish a **higher** version with the fix. Updaters do not normally go back to an older one. Also mark the good release as **latest** on GitHub, because the website's download links use that.

## Adding Windows and Linux

- **Windows signing needs two passes:** sign the program, pack the installer, sign the installer. The signing job packs the app again, so it needs the models and the built interface from the build job.
- **Tauri changes the program while packing**, which breaks a signature made before. Pack with `tauri bundle --bundles nsis --no-sign --no-binary-patching`.
- **Create the update signature after Windows signing**, with an explicit `tauri signer sign`. Signing changes the file.
- SignPath's action is `signpath/github-action-submit-signing-request@f6fab66967157cd0cb21458b70a4dcf0d0c273eb` (v3). It waits for approval by hand, so allow a long timeout. Fail the job unless `Get-AuthenticodeSignature` says **Valid** for every `.exe`.
- The first unsigned Windows beta needs its own path without the signing job. Mark it as a GitHub pre-release, so that it changes neither the feeds nor the `latest` link.
- Linux builds need a prepared container or a cache for the build packages, and `APPIMAGE_EXTRACT_AND_RUN=1`, because containers have no FUSE.

## Secrets and variables

Use [environment secrets](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments), not repository secrets.

| Environment | Secrets | Approval |
|---|---|---|
| `sign-mac` | `DEVELOPER_ID_P12`, `P12_PASSWORD`, `NOTARY_KEY`, `NOTARY_KEY_ID`, `NOTARY_ISSUER` | Owner |
| `sign-windows` | `SIGNPATH_API_TOKEN` | Owner, and again in SignPath |
| `update-keys` | `SPARKLE_PRIVATE_KEY`, later `TAURI_SIGNING_PRIVATE_KEY` and its password | Owner |
| `website` | `VERCEL_TOKEN` | None. It runs after publishing |

The workflows also read these **variables**. They are not secret. Set them in the same environment, under **Environment variables**, before the first run:

| Environment | Variable | Value |
|---|---|---|
| `website` | `VERCEL_CLI_VERSION` | An exact version of the `vercel` package |
| `website` | `VERCEL_ORG_ID` | The Vercel account or team ID |
| `website` | `VERCEL_UPDATES_PROJECT_ID` | The ID of the `talkeo-updates` project, not of the website |
| `sign-windows` | `SIGNPATH_ORG` | The SignPath organization ID. Only needed for Windows signing |

`vercel link`, run in a folder outside the repository, writes both Vercel IDs to `.vercel/project.json`.

**Owner:** keep offline copies of the Developer ID certificate and of both update keys. Installed apps may refuse updates if an update key is lost.

## Safety

- [ ] Limit the first three environments to `v*` tags. `website` must also allow `main`, for runs by hand.
- [ ] Only the owner can create `v*` tags. A published tag is never moved.
- [ ] Turn on [immutable releases](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases) before the first public one.
- [ ] [Pin every action to a full commit](https://docs.github.com/en/actions/reference/security/secure-use), also in `ci.yml`, which uses `checkout@v4` today.
- [ ] Never use `pull_request_target`. Never use a self-hosted runner.
- [ ] Require approval before workflows run for outside contributors.
- [ ] Do not restore caches in signing jobs.

## What CI cannot prove

Hosted Macs cannot approve privacy permissions. Wayland and Windows on ARM are not covered. Test those by hand: the [Mac checks](permissions-onboarding.md#manual-checks-on-a-signed-build), the [Windows checks](distribution-windows.md#acceptance) and the [Linux table](distribution-linux.md#test-table).

## Acceptance

- [ ] A test tag produces a draft with exactly the expected files, and nothing public changes
- [ ] No build job can read a secret
- [ ] `gh attestation verify Talkeo-mac-arm64.dmg --repo chiranz/talkeo` succeeds
- [ ] Publishing changes the feeds, and an installed older version finds the update
- [ ] Pointing the feeds back to an older tag has been tried once
