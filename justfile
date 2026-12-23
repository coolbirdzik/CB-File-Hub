# justfile for CB File Hub
# Cross-platform build system for Flutter application
# Works on: Windows (PowerShell/cmd/Git Bash), Linux, macOS
#
# Usage: just <recipe> [args...]
#   just                          # show help
#   just e2e Navigation           # run one E2E suite
#   just e2e                      # all E2E suites (single process)
#   just e2e-parallel             # all E2E suites (parallel + dashboard)
#   just analyze                  # CI checks: format, analyze, unit/widget tests
#   just format                   # format code

# Shell config: use bash on all platforms
set windows-shell := ["C:/Program Files/Git/bin/bash.exe", "-c"]
set shell := ["bash", "-c"]

# Variables
project_dir := "cb_file_manager"
flutter := "flutter"
build_dir := project_dir / "build"
pubspec := project_dir / "pubspec.yaml"
e2e_device := env("E2E_DEVICE", "windows")
test_reporter := env("TEST_REPORTER", "expanded")

# Cloud backup OAuth ids live in a git-ignored .env at the repo root (template:
# .env.example). Recipes that call flutter directly pass it through; the ones
# that go through scripts/build.sh get it from the script instead.
env_file := justfile_directory() / ".env"
dart_env := if path_exists(env_file) == "true" { "--dart-define-from-file=../.env" } else { "" }

# Default recipe: show help
default:
    @just --list --unsorted

# =============================================================================
# Development
# =============================================================================

# Install dependencies
deps:
    cd {{project_dir}} && {{flutter}} pub get

# Fetch the bundled llama.cpp Windows runtime (Vulkan DLLs + llama-server.exe).
# These large binaries are not committed to git; the Windows build bundles them
# from cb_file_manager/windows/llama/, so they must be fetched before building.
fetch-llama:
    bash scripts/fetch_llama_runtime.sh

fetch-aria2:
    bash scripts/fetch_aria2_runtime.sh

# Textures and sky photos (CC0, Poly Haven) for PC VR mode's surroundings.
fetch-vr-textures:
    bash scripts/fetch_vr_textures.sh

# Build the smaller Windows FFmpeg runtime (Linux cross compiler; WSL on Windows).
build-windows-ffmpeg:
    {{if os() == "windows" { "wsl.exe -- bash scripts/build_windows_ffmpeg.sh" } else { "bash scripts/build_windows_ffmpeg.sh" }}}

# Run flutter doctor
doctor:
    {{flutter}} doctor -v

# Clean build artifacts
clean:
    cd {{project_dir}} && {{flutter}} clean
    rm -rf {{project_dir}}/build/windows/CMakeCache.txt 2>/dev/null || true
    rm -rf {{project_dir}}/build/windows/CMakeFiles 2>/dev/null || true
    rm -rf {{project_dir}}/build/windows/.cmake 2>/dev/null || true
    rm -rf {{project_dir}}/.dart_tool 2>/dev/null || true
    rm -rf {{project_dir}}/windows/flutter/ephemeral 2>/dev/null || true
    rm -rf {{project_dir}}/linux/flutter/ephemeral 2>/dev/null || true
    rm -rf {{project_dir}}/macos/Flutter/ephemeral 2>/dev/null || true

# Deep clean (remove all build files)
deep-clean:
    cd {{project_dir}} && {{flutter}} clean
    rm -rf {{project_dir}}/build/windows 2>/dev/null || true
    rm -rf {{project_dir}}/build/linux 2>/dev/null || true
    rm -rf {{project_dir}}/build/macos 2>/dev/null || true
    rm -rf {{project_dir}}/.dart_tool 2>/dev/null || true
    rm -rf {{project_dir}}/.flutter-plugins 2>/dev/null || true
    rm -rf {{project_dir}}/.flutter-plugins-dependencies 2>/dev/null || true
    rm -rf {{project_dir}}/.packages 2>/dev/null || true
    rm -rf {{project_dir}}/windows/flutter/ephemeral 2>/dev/null || true
    rm -rf {{project_dir}}/linux/flutter/ephemeral 2>/dev/null || true
    rm -rf {{project_dir}}/macos/Flutter/ephemeral 2>/dev/null || true
    rm -rf {{project_dir}}/ios/.symlinks 2>/dev/null || true
    rm -rf {{project_dir}}/ios/Flutter/Flutter.framework 2>/dev/null || true
    rm -rf {{project_dir}}/ios/Flutter/Flutter.podspec 2>/dev/null || true

# Run the same checks as the CI analyze job (no E2E)
analyze:
    bash scripts/check_quality.sh {{flutter}}

# Static analysis only
lint:
    cd {{project_dir}} && {{flutter}} analyze

# Format code
format:
    bash scripts/format_dart.sh

# Verify code quality (format check + analyze)
verify:
    bash scripts/format_dart.sh --output=none --set-exit-if-changed
    cd {{project_dir}} && {{flutter}} analyze

# Check format only
verify-format:
    bash scripts/format_dart.sh --output=none --set-exit-if-changed

# =============================================================================
# Testing
# =============================================================================

# Run unit + widget tests
test:
    cd {{project_dir}} && {{flutter}} test --reporter {{test_reporter}}

# Inspect an existing report without rerunning tests or native build hooks.
test-times report="build/unit_test_report.jsonl":
    cd {{project_dir}} && dart tool/test_timing_report.dart "{{report}}"

# Complete desktop coverage with one build/launch (same runner as CI/release).
e2e-desktop suite="": deps fetch-llama fetch-aria2
    node scripts/ci/e2e_run.mjs {{ if suite == "" { "--all" } else { "--suites " + suite } }}

# Rerun failed desktop suites; an empty failure list performs no build.
e2e-desktop-failed:
    node scripts/ci/e2e_run.mjs --failed

# Kill all CB File Hub app processes
kill-cb:
    @echo "Killing CB File Hub processes..."
    taskkill //F //IM cb_file_hub.exe //T 2>/dev/null || true
    taskkill //F //IM "CB File Hub.exe" //T 2>/dev/null || true
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command 'Get-Process | Where-Object { ($_.ProcessName -match "^(cb_file_hub|CB File Hub)$") -or ($_.Path -and $_.Path -like "*cb_file_manager*build*windows*") } | Stop-Process -Force -ErrorAction SilentlyContinue' 2>/dev/null || true

# E2E single-process: build once, run all (or one suite). Fastest for local iteration.
# Generates dashboard at cb_file_manager/build/e2e_dashboard/index.html when done.
#
# Filter is a substring match against the FULL test name "Group testname":
#   just e2e "Multi-Select"                          # whole suite
#   just e2e "select all with Ctrl+A"                # one specific test
#   just e2e "rename"                                # all tests with "rename"
# See `just e2e-list` for available test names.
#
# Options: just e2e "rename" true true               (full_startup, full_screenshots)
e2e suite="" full_startup="false" full_screenshots="false" no_open="false": kill-cb
    cd {{project_dir}} && dart tool/e2e_allure.dart {{ if suite != "" { '--plain-name "' + suite + '"' } else { "" } }} {{ if full_startup == "true" { "--full-startup" } else { "" } }} {{ if full_screenshots == "true" { "--full-screenshots" } else { "" } }} {{ if no_open == "true" { "--no-open" } else { "" } }}

# Open the dashboard in default browser (cross-platform)
dashboard:
    cd {{project_dir}} && dart tool/e2e_dashboard.dart --build-dir build
    just _open-dashboard
    @echo "Dashboard: file://$(pwd)/{{project_dir}}/build/e2e_dashboard/index.html"

# List all available E2E test cases (group + test name).
# Use the printed names with `just e2e "<name>"` to run specific tests.
e2e-list:
    @echo "Available E2E test cases (use as: just e2e \"<name>\"):"
    @echo ""
    @grep -hE "^[[:space:]]*(group\\(|testWidgets\\()'" {{project_dir}}/integration_test/app_e2e_test.dart {{project_dir}}/integration_test/video_thumbnails_e2e_test.dart {{project_dir}}/integration_test/media_kit_playback_e2e_test.dart {{project_dir}}/integration_test/ffmpeg_thumbnail_e2e_test.dart {{project_dir}}/integration_test/file_drag_drop_e2e_test.dart {{project_dir}}/integration_test/breadcrumb_address_bar_overflow_e2e_test.dart {{project_dir}}/integration_test/torrent_library_e2e_test.dart 2>/dev/null | sed -E -e "s|^[[:space:]]*group\\('([^']+)'.*|\\n[\\1]|" -e "s|^[[:space:]]*testWidgets\\('([^']+)'.*|  - \\1|"

# Show which E2E suites CI would run for your changes (committed + uncommitted).
# Rules: cb_file_manager/integration_test/e2e_impact.json
#   just e2e-affected            # vs the branch upstream (else develop)
#   just e2e-affected main       # vs another base
e2e-affected base="":
    node scripts/ci/e2e_select.mjs {{base}}

# Internal: open dashboard in default browser
[private]
_open-dashboard:
    @cmd.exe //c start "" "{{project_dir}}\\build\\e2e_dashboard\\index.html" 2>/dev/null || xdg-open "{{project_dir}}/build/e2e_dashboard/index.html" 2>/dev/null || open "{{project_dir}}/build/e2e_dashboard/index.html" 2>/dev/null || true

# E2E parallel runner + dashboard (full run)
# Default workers = half the CPU cores (clamped 2..6). Override via:
#   - args: just e2e-parallel "" 4
#   - env:  CB_E2E_MAX_PARALLEL=4 just e2e-parallel
# Options: just e2e-parallel Navigation  |  just e2e-parallel "" 4 true true true
e2e-parallel suite="" max_parallel="" rerun="false" no_open="false" full_startup="false" full_screenshots="false": kill-cb
    cd {{project_dir}} && dart tool/e2e_parallel.dart {{ if suite != "" { '--plain-name "' + suite + '"' } else { "" } }} {{ if max_parallel != "" { "--max-parallel " + max_parallel } else { "" } }} {{ if rerun == "true" { "--rerun-failed" } else { "" } }} {{ if no_open == "true" { "--no-open" } else { "" } }} {{ if full_startup == "true" { "--full-startup" } else { "" } }} {{ if full_screenshots == "true" { "--full-screenshots" } else { "" } }}

# E2E serial runner (debug exact order)
e2e-serial suite="" rerun="false" no_open="false" full_startup="false" full_screenshots="false": kill-cb
    cd {{project_dir}} && dart tool/e2e_allure.dart {{ if suite != "" { '--plain-name "' + suite + '"' } else { "" } }} {{ if rerun == "true" { "--rerun-failed" } else { "" } }} {{ if no_open == "true" { "--no-open" } else { "" } }} {{ if full_startup == "true" { "--full-startup" } else { "" } }} {{ if full_screenshots == "true" { "--full-screenshots" } else { "" } }}

# E2E plain output (no dashboard, useful for debugging)
e2e-plain full_startup="false" full_screenshots="false": kill-cb
    cd {{project_dir}} && dart tool/run_e2e_with_log.dart {{ if full_startup == "true" { "--full-startup" } else { "" } }} {{ if full_screenshots == "true" { "--full-screenshots" } else { "" } }}

# Rerun only previously-failed E2E tests
e2e-failed no_open="false" full_startup="false" full_screenshots="false": kill-cb
    cd {{project_dir}} && dart tool/e2e_allure.dart --rerun-failed {{ if no_open == "true" { "--no-open" } else { "" } }} {{ if full_startup == "true" { "--full-startup" } else { "" } }} {{ if full_screenshots == "true" { "--full-screenshots" } else { "" } }}

# flutter clean + pub get + E2E (fix MSB3073 / bad build)
e2e-clean full_startup="false" full_screenshots="false": kill-cb
    cd {{project_dir}} && {{flutter}} clean
    cd {{project_dir}} && {{flutter}} pub get
    cd {{project_dir}} && {{flutter}} test integration_test -d {{e2e_device}} --dart-define=CB_E2E=true --dart-define=CB_E2E_FAST={{ if full_startup == "true" { "false" } else { "true" } }} --dart-define=CB_E2E_FULL_SCREENSHOTS={{full_screenshots}} --reporter {{test_reporter}}

# Run E2E by test file name
e2e-file file suite="": kill-cb
    cd {{project_dir}} && dart tool/e2e_parallel.dart --file {{file}} {{ if suite != "" { '--plain-name "' + suite + '"' } else { "" } }}

# Run the app on a device with the local .env applied (default: windows)
run device="windows": deps
    @if [ "{{device}}" = "windows" ]; then bash scripts/fetch_vr_textures.sh; fi
    cd {{project_dir}} && {{flutter}} run -d {{device}} {{dart_env}}

# The app gets the simulator through this run's XR_RUNTIME_JSON. Starting the simulator can still turn on its
# "XR Simulator runtime enabled" switch, which makes it the system OpenXR runtime instead of Meta Horizon Link:
# switch it off (or set Link active again) before using Link. Override the install folder with XRSIM_DIR.
# A script file, not a shebang recipe: just needs cygpath for those on Windows, which PowerShell lacks.
# Run the Windows app in VR mode with Meta XR Simulator as its headset (the whole app shows in the simulator window)
run-xrsim: deps fetch-vr-textures
    bash scripts/run_xrsim.sh "{{project_dir}}" "{{flutter}}" {{dart_env}}

# Picks the only adb device, or lists them; pass the serial to skip that: `just run-quest emulator-5554`.
# Run the Quest build (CB_QUEST=true: VR player, OpenXR) with hot reload on a headset or the Meta Spatial Simulator
run-quest device="": deps
    serial=$(bash scripts/pick_adb_device.sh "{{device}}") \
        && cd {{project_dir}} && {{flutter}} run -d "$serial" --dart-define=CB_QUEST=true {{dart_env}}

# Run the macOS debug app with its own privacy permissions (not the terminal's)
# and attach for hot reload. Use instead of `just run macos` when the app needs
# Full Disk Access; app logs go to cb_file_manager/build/macos/dev_app.log.
macos-dev: deps
    bash scripts/macos_dev.sh {{dart_env}}

# =============================================================================
# Build
# =============================================================================

# Build the unpacked Windows portable bundle
windows: windows-portable-test

# Build the unpacked Windows release for testing and print the executable path
windows-portable-test: deps fetch-llama fetch-aria2 fetch-vr-textures
    cd {{project_dir}} && {{flutter}} build windows --release --no-pub {{dart_env}}
    @cd {{build_dir}}/windows/x64/runner/Release && \
        for file in cb_file_hub.exe flutter_windows.dll data/app.so llama/llama-server.exe aria2/aria2c.exe; do \
            if [ ! -f "$file" ]; then printf 'Missing release file %s\n' "$file" >&2; exit 1; fi; \
        done && cygpath -aw cb_file_hub.exe

# Build Windows MSI installer
windows-msi:
    bash scripts/build.sh windows-msi

# Build Windows MSIX (interactive: prompts for cert path + password)
windows-msix:
    printf "Certificate path: "; read -r CERT_PATH; printf "Certificate password: "; stty -echo; read -r CERT_PASSWORD; stty echo; echo ""; MSIX_CERT_PATH="$CERT_PATH" MSIX_CERT_PASSWORD="$CERT_PASSWORD" MSIX_REQUIRE_SIGNING=true bash scripts/build.sh windows-msix

# Build Store-ready Windows MSIX (x.y.z.0 version format)
windows-msix-store:
    printf "Certificate path: "; read -r CERT_PATH; printf "Certificate password: "; stty -echo; read -r CERT_PASSWORD; stty echo; echo ""; MSIX_CERT_PATH="$CERT_PATH" MSIX_CERT_PASSWORD="$CERT_PASSWORD" MSIX_REQUIRE_SIGNING=true MSIX_VERSION_OVERRIDE="$(bash scripts/version.sh name).0" bash scripts/build.sh windows-msix

# Build Android APK
android: clean deps
    cd {{project_dir}} && {{flutter}} build apk --release --split-per-abi {{dart_env}}

# Build Android AAB
android-aab: clean deps
    cd {{project_dir}} && {{flutter}} build appbundle --release {{dart_env}}

# Docs: docs/features/13-meta-quest.md
# Build the Meta Quest 3/3S Horizon Store APK (arm64, VR player, store manifest check)
android-quest: clean deps
    cd {{project_dir}} && {{flutter}} build apk --release --target-platform android-arm64 --dart-define=CB_QUEST=true {{dart_env}}
    node scripts/check_quest_manifest.mjs "$(find {{build_dir}}/app/intermediates/merged_manifest/release -name AndroidManifest.xml | head -n 1)"
    cd {{build_dir}}/app/outputs/flutter-apk && cp app-release.apk "CBFileHub-quest-$(grep '^version:' ../../../../pubspec.yaml | sed 's/version: *//; s/+.*//').apk" && ls -1 CBFileHub-quest-*.apk

# With several adb devices attached you get a numbered list, or pass the serial: `just android-quest-debug 2G0YC5ZF9P08C5`.
# The device is picked before the build, so a missing headset fails early.
# The ABI follows the device: arm64 on a headset, x64 on the Meta Spatial Simulator.
# Build the debug Meta Quest APK, install it on the headset or simulator (developer mode, USB debugging allowed) and launch it.
android-quest-debug device="": deps
    serial=$(bash scripts/pick_adb_device.sh "{{device}}") \
        && abi=$(adb -s "$serial" shell getprop ro.product.cpu.abi | tr -d '\r') \
        && case "$abi" in x86_64) platform=android-x64 ;; *) platform=android-arm64 ;; esac \
        && echo "Device ABI $abi -> $platform" \
        && (cd {{project_dir}} && {{flutter}} build apk --debug --target-platform "$platform" --dart-define=CB_QUEST=true {{dart_env}}) \
        && adb -s "$serial" install -r {{build_dir}}/app/outputs/flutter-apk/app-debug.apk \
        && adb -s "$serial" shell monkey -p "${ANDROID_APPLICATION_ID:-com.cbv.filehub}" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1 \
        && echo "Launched on $serial"

# Upload the built Quest APK to a Horizon Store release channel (needs META_APP_ID + META_APP_SECRET or META_TOKEN; see store/horizon/README.md)
android-quest-upload channel="alpha":
    #!/usr/bin/env bash
    set -euo pipefail
    apk=$(ls -1t {{build_dir}}/app/outputs/flutter-apk/CBFileHub-quest-*.apk 2>/dev/null | head -n 1)
    [ -n "$apk" ] || { echo "No Quest APK: run 'just android-quest' first" >&2; exit 1; }
    [ -n "${META_APP_ID:-}" ] || { echo "META_APP_ID is not set" >&2; exit 1; }
    auth=()
    if [ -n "${META_APP_SECRET:-}" ]; then auth=(--app-secret "$META_APP_SECRET");
    elif [ -n "${META_TOKEN:-}" ]; then auth=(--token "$META_TOKEN");
    else echo "Set META_APP_SECRET or META_TOKEN" >&2; exit 1; fi
    age=()
    if [ -n "${META_AGE_GROUP:-}" ]; then age=(--age-group "$META_AGE_GROUP");
    else echo "META_AGE_GROUP unset: Meta keeps this upload as a draft"; fi
    ovr-platform-util upload-quest-build --app-id "$META_APP_ID" "${auth[@]}" "${age[@]}" --apk "$apk" --channel "{{channel}}" --notes "CB File Hub $(basename "$apk" .apk)"

# Build and check the Windows package for Meta's Link PC-VR store (no GitHub self-updater; see store/link-pcvr/README.md)
windows-link: deps fetch-llama fetch-aria2 fetch-vr-textures
    cd {{project_dir}} && {{flutter}} build windows --release --no-pub --dart-define=CB_LINK_STORE=true {{dart_env}}
    node scripts/package_link_store.mjs "{{build_dir}}/windows/x64/runner/Release" "{{build_dir}}/windows/link-store/CBFileHub"

# Upload the Link PC-VR package to a release channel (needs META_LINK_APP_ID + META_LINK_APP_SECRET or META_TOKEN)
windows-link-upload channel="alpha":
    #!/usr/bin/env bash
    set -euo pipefail
    package="{{build_dir}}/windows/link-store/CBFileHub"
    [ -f "$package/cb_file_hub.exe" ] || { echo "No package: run 'just windows-link' first" >&2; exit 1; }
    [ -n "${META_LINK_APP_ID:-}" ] || { echo "META_LINK_APP_ID is not set (not the Quest app's META_APP_ID)" >&2; exit 1; }
    if [ -n "${META_LINK_APP_SECRET:-}" ]; then auth=(--app-secret "$META_LINK_APP_SECRET");
    elif [ -n "${META_TOKEN:-}" ]; then auth=(--token "$META_TOKEN");
    else echo "Set META_LINK_APP_SECRET or META_TOKEN" >&2; exit 1; fi
    version=$(bash scripts/version.sh name)
    # A bare --vr opens the whole app in the headset (windows/vr_mode/vr_mode.cpp).
    ovr-platform-util upload-rift-build --app-id "$META_LINK_APP_ID" "${auth[@]}" --build-dir "$(cygpath -aw "$package")" --launch-file cb_file_hub.exe --launch-params=--vr --channel "{{channel}}" --version "$version" --notes "CB File Hub $version"

# Build Linux portable tar.gz and .deb (Debian/Ubuntu; .deb needs dpkg-deb)
linux:
    bash scripts/build.sh linux

# Build macOS DMG (signed with the Apple Development cert of $MACOS_TEAM_ID if set and in the keychain, else "CB File Hub Signing", else ad-hoc; output: build/macos/dmg/*.dmg)
macos:
    bash scripts/build.sh macos

# Build iOS
ios: clean deps
    cd {{project_dir}} && {{flutter}} build ios --release --no-codesign {{dart_env}}

# Build all platforms (best-effort, skips failures)
all:
    just windows || echo "Windows build failed"
    just windows-msi || echo "Windows MSI build failed"
    just android || echo "Android APK build failed"
    just android-aab || echo "Android AAB build failed"
    just linux || echo "Linux build failed"
    if [ "$(uname)" = "Darwin" ]; then just macos || echo "macOS build failed"; just ios || echo "iOS build failed"; fi

# =============================================================================
# Version & Release
# =============================================================================

# Show current version
version:
    @bash scripts/version.sh full

# Show version details
version-info:
    @echo "Version: $(bash scripts/version.sh name)"
    @echo "Build:   $(bash scripts/version.sh build)"
    @echo "Full:    $(bash scripts/version.sh full)"

# Calculate next patch version (x.x.X)
next-patch:
    @bash scripts/version.sh name | awk -F. '{print $1"."$2"."$3+1}'

# Calculate next minor version (x.X.0)
next-minor:
    @bash scripts/version.sh name | awk -F. '{print $1"."$2+1".0"}'

# Calculate next major version (X.0.0)
next-major:
    @bash scripts/version.sh name | awk -F. '{print $1+1".0.0"}'

# Update version in pubspec.yaml
update-version new_version:
    bash scripts/version.sh set-version {{new_version}}

# Bump patch version in pubspec.yaml (no commit or tag)
bump-patch:
    bash -c 'NEW_VER=$(bash scripts/version.sh name | awk -F. "{print \$1\".\"\$2\".\"\$3+1}"); echo "Bumping patch version to $NEW_VER"; bash scripts/version.sh set-version $NEW_VER'

# Bump minor version in pubspec.yaml (no commit or tag)
bump-minor:
    bash -c 'NEW_VER=$(bash scripts/version.sh name | awk -F. "{print \$1\".\"\$2+1\".0\"}"); echo "Bumping minor version to $NEW_VER"; bash scripts/version.sh set-version $NEW_VER'

# Bump major version in pubspec.yaml (no commit or tag)
bump-major:
    bash -c 'NEW_VER=$(bash scripts/version.sh name | awk -F. "{print \$1+1\".0.0\"}"); echo "Bumping major version to $NEW_VER"; bash scripts/version.sh set-version $NEW_VER'

# Bump build number (runs verify first)
bump-build: verify
    bash scripts/version.sh bump
    git add {{pubspec}}
    git commit -m "chore: bump build number to $(bash scripts/version.sh build)" || echo "Nothing to commit"

# Release E2E gate alone (also runs inside release-*): CI E2E suites not yet passed on HEAD; --status shows progress
release-e2e *args:
    node scripts/release_e2e_gate.mjs {{args}}

# Create patch release (x.x.X) after verify + the local E2E gate, then pick a remote and push branch + tag
release-patch: verify
    PUBSPEC={{pubspec}} bash scripts/release.sh patch

# Create minor release (x.X.0) after verify + the local E2E gate, then pick a remote and push branch + tag
release-minor: verify
    PUBSPEC={{pubspec}} bash scripts/release.sh minor

# Create major release (X.0.0) after verify + the local E2E gate, then pick a remote and push branch + tag
release-major: verify
    PUBSPEC={{pubspec}} bash scripts/release.sh major

# Retag: recreate annotated tag and force-push (interactive)
retag tag remote="origin":
    git tag -f -a "{{tag}}" -m "Rebuild {{tag}} - auto-incremented build number"
    git push "{{remote}}" "{{tag}}" -f

# Retag with interactive remote selection (lists available remotes)
retag-one tag:
    bash scripts/retag.sh {{tag}}

# =============================================================================
# Git shortcuts
# =============================================================================

# Git status (short)
git-status:
    @git status --short

# Push current branch to origin
git-push:
    git push origin $(git branch --show-current)

# Push tags to origin
git-push-tags:
    git push --tags
