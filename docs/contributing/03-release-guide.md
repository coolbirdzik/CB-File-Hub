# Release Guide

## Version & Build Number System

The project uses **Semantic Versioning** with an auto-incrementing build number:

```
version: {major}.{minor}.{patch}+{build_number}
# Example: version: 1.2.3+5
```

- **`{major}.{minor}.{patch}`** — Version name, set manually before release.
- **`+{build_number}`** — Auto-incremented by CI on every build. Stored in `pubspec.yaml` and committed back to the repo.

This ensures every build (even the same tag pushed multiple times) gets a unique build number across all platforms.

---

## Quick Release (Recommended)

```bash
# 1. Create a patch/minor/major release
just release-patch   # bump x.x.{Y+1}
just release-minor  # bump x.{Y+1}.0
just release-major  # bump {X+1}.0.0

# 2. Push to trigger CI builds
git push origin main && git push origin v1.2.3
```

> **Note:** `just release-*` first runs `just verify` (`dart format` + `flutter analyze`), then the
> local E2E gate (`scripts/release_e2e_gate.mjs`): every CI E2E suite must pass on Windows on the
> exact commit being released (clean working tree required). If either fails, the release stops
> before the version commit and tag are created.
>
> Each suite's pass is recorded under `cb_file_manager/build/release-e2e/<fingerprint>/`, so after
> a failure, rerunning on the same source only runs the suites that have not passed. Committing a
> fix changes the fingerprint and runs every suite again. Run the gate on its own with
> `just release-e2e` (`just release-e2e --status` shows what has passed); logs are in
> `cb_file_manager/build/e2e-logs/<suite>.log`.

CI will automatically:
1. Validate the tag matches `pubspec.yaml` version.
2. Increment the build number (`+1`, `+2`, ...).
3. Commit the updated `pubspec.yaml` back to the repo.
4. Build release artifacts (Windows portable ZIP, Windows MSI, Windows MSIX, Android APK, Android AAB).
5. Create a GitHub Release with changelog and download links (MSIX excluded, see below).
6. Upload the MSIX to Microsoft Partner Center, commit the submission for certification, and automatically publish after approval (`targetPublishMode: Immediate`).

The MSIX is **not** attached to the GitHub Release. It is signed with a self-signed
certificate that only the Store accepts (the Store re-signs it on publish). Installed
directly, Windows rejects it with `0x800B010A`. Windows users outside the Store get
the portable ZIP or MSI instead.

For Microsoft Store and MSIX signing details, see:

- `docs/guides/02-microsoft-store-submission-guide.md`

---

## Android-only Google Play release

Use **Actions → Android Only Release → Run workflow** for an Android hotfix
when the Windows release is already approved. Push the workflow to the default
branch first, then select the branch containing the Android fix (normally
`main`). No retag is needed.

- `play_track`: defaults to `internal`; use `production` for the production
  track, another testing track name, or `internalsharing` for a sharing build.
- `play_status`: `completed` uploads a release ready for Google's review and
  publishing process; `draft` leaves a draft. Internal sharing ignores this
  field.
- The version name comes from the selected commit's `pubspec.yaml`. Android's
  version code is `max(pubspec build + 1, highest Google Play version code + 1)`.
  For example, Play's highest code `35` results in at least `36`.
- The workflow signs the AAB, checks its native libraries for 16 KB alignment,
  saves a versioned workflow artifact, and uploads it using the existing
  `Production` environment's Android signing and Google Play configuration.
- It does not modify `pubspec.yaml`, push commits/tags, update the GitHub
  Release, or build/submit Windows packages. The approved Microsoft Store
  release stays in place.

For another upload, start a **new workflow run** so the version code is queried
again. To include a newer fix, select its branch; rerunning an old run uses its
original source commit. `retag` and **Build and Release** still run the full
multi-platform release.

---

## Manual Build (Local or Custom CI)

### Check current version

```bash
make version        # shows: 1.2.3+5
make version-info   # shows version_name, build_number separately
```

### Verify code before commit

```bash
make verify          # dart format + flutter analyze
```

### Bump build number manually

```bash
make bump-build      # runs verify, bumps +5 → +6, commits to git
```

### Update version name (creates new release point)

```bash
make update-version NEW_VERSION=1.3.0   # sets 1.3.0+1
make release-patch                        # then tag & push
```

### Build locally

```bash
make android        # Android APK
make windows        # Windows portable
make linux          # Linux
make macos          # macOS (macOS only)
```

### Custom build with explicit version

```bash
# Set specific version/build
sed -i 's/version:.*/version: 1.2.3+7/' cb_file_manager/pubspec.yaml
make android
```

---

## How It Works

### CI Flow (`.github/workflows/release.yml`)

```
git push tag "v1.2.3"
    │
    ▼
generate-release-notes job (pushes nothing):
    │
    ├─ Read pubspec: version: 1.2.3+5
    ├─ Validate tag "v1.2.3" == "v1.2.3" ✅
    └─ NEW_BUILD = 5 + 1 = 6
    │
    ▼
quality job (format, analyze, unit/widget tests) and all build jobs.
Every desktop build gets CB_BUILD_NUMBER=6 (scripts/build.sh reads it);
Android uses max(6, next Google Play versionCode):
    │
    ├─ Android:  versionName=1.2.3, versionCode=6 or higher
    ├─ Windows:  portable/MSI/MSIX built from build number 6
    ├─ macOS:    CFBundleShortVersion=1.2.3, CFBundleVersion=6
    └─ Linux:    .deb + tar.gz (Debian 12/13 and Ubuntu 22.04/24.04 containers),
                 each .deb installed on clean images by test-linux-packages
    │
    ▼  only when quality, every build and the Linux package tests passed
create-release: GitHub Release with all artifacts
    │
    ├─ publish-google-play:      upload the AAB, descriptions and images
    ├─ publish-microsoft-store:  submit the MSIX for certification
    ├─ bump-build-number:        commit "version: 1.2.3+6" to main
    └─ deploy-website:           refresh coolbird.net download links
```

Nothing reaches a store before the GitHub Release exists, and `main` is only
changed after it. A failed run therefore leaves stores and `main` untouched;
fix the problem and rerun, which reuses the same build number. Only one
release workflow runs at a time (`concurrency: release`).

### Retagging Same Version

```bash
# Recreate annotated tag and force-push
bash scripts/retag.sh v1.2.3

# Previous run failed before create-release: main is still +5, so CI builds 6 again.
# Previous run succeeded: bump-build-number set +6, so CI builds 7.
```

This is fully **repo-based** — no dependency on GitHub Run IDs, works with any git provider.

---

## Platform Artifacts

| Platform | Artifact | Notes |
|---|---|---|
| Android | `CBFileManager-{ver}-{arch}.apk` | arm64-v8a, armeabi-v7a, x86_64 |
| Android | `CBFileManager-{ver}.aab` | For Google Play |
| Windows | `CBFileManager-{ver}-windows-portable.zip` | No install needed |
| Windows | `CBFileManager-Setup-{ver}.msi` | Classic desktop installer |
| Windows | `CBFileManager-{ver}.msix` | Microsoft Store only (workflow artifact + automatic Store publication after certification, not on GitHub Release) |
| Linux (Debian 12) | `CBFileHub-{ver}-linux-amd64.deb`, `CBFileHub-{ver}-linux-x64.tar.gz` | FFmpeg 5 / libavcodec59 |
| Linux (Debian 13) | `CBFileHub-{ver}-linux-debian13-amd64.deb`, `CBFileHub-{ver}-linux-debian13-x64.tar.gz` | FFmpeg 7 / libavcodec61 |
| Linux (Ubuntu 24.04 / Mint 22) | `CBFileHub-{ver}-linux-ubuntu24.04-amd64.deb`, `CBFileHub-{ver}-linux-ubuntu24.04-x64.tar.gz` | FFmpeg 6 / libavcodec60 |
| Linux (Ubuntu 22.04 / Mint 21) | `CBFileHub-{ver}-linux-ubuntu22.04-amd64.deb`, `CBFileHub-{ver}-linux-ubuntu22.04-x64.tar.gz` | FFmpeg 4 / libavcodec58 |

Choose the build matching the distribution. The subtitle worker links FFmpeg
directly, so sharing the `libmpv2` soname does not make Debian 12, Debian 13 and
Ubuntu 24.04 packages interchangeable. CI installs each package in a clean image
of its target distro and checks all bundled ELF files, including the worker.

---

## Retagging (Beta / Hotfix Builds)

For beta or hotfix scenarios where the version stays the same but you need multiple CI builds with incrementing build numbers:

```bash
# Pick one of the 10 latest tags (Enter takes the newest), push to origin
just retag

# Specific version, no list
just retag v1.2.3

# Pick the remote too; RETAG_COUNT changes how many tags are listed
RETAG_COUNT=20 just retag-one
```

These recreate the annotated tag **on HEAD** and force-push it. A tag that
differs from the version in `pubspec.yaml` fails the release build, so the
script asks before it moves one. Each run increments the build number:
```
v1.2.3 push #1 → build_number: +2
v1.2.3 push #2 → build_number: +3
v1.2.3 push #3 → build_number: +4  (beta 3)
...
```

---

## Makefile Targets Reference

| Target | Description |
|---|---|
| `make version` | Show current full version |
| `make version-info` | Show version name + build number separately |
| `make verify` | Run `dart format` + `flutter analyze` |
| `make bump-build` | Run verify, increment build number, commit to git |
| `make update-version NEW_VERSION=x.y.z` | Set new version name (resets build_number to +1) |
| `make release-patch` | Run verify, bump patch, create tag, commit |
| `make release-minor` | Run verify, bump minor, create tag, commit |
| `make release-major` | Run verify, bump major, create tag, commit |
| `just retag` | Pick one of the latest tags, recreate it on HEAD and push |
| `bash scripts/retag.sh v1.2.3` | Recreate annotated tag and force-push |

---

## Troubleshooting

### Tag mismatch error in CI

```
Tag v1.2.3 does not match pubspec version v1.2.4
```

The tag must match the version name in `pubspec.yaml`. Either:
- Update the tag: `git tag -a "v1.2.4" ... && git push -f origin v1.2.4`
- Update pubspec: `make update-version NEW_VERSION=1.2.3`

### Build number not incrementing

Ensure the CI job has write permission to commit back to the repo. The `release.yml` workflow uses `secrets.GITHUB_TOKEN` with default write permissions.

### Multiple CI runs for same tag

Each push of the same tag creates a new build with an incremented build number. This is intentional — allows hotfix rebuilds without version changes.
