#!/usr/bin/env bash
# Run the Windows app with Meta XR Simulator as its OpenXR runtime:
# `run_xrsim.sh <project dir> <flutter> [flutter run args...]` (from `just run-xrsim`).
# Starts the simulator if it is not running. The app gets it through this
# run's XR_RUNTIME_JSON; the simulator's own "XR Simulator runtime enabled"
# switch may still make it the system runtime instead of Meta Horizon Link.
# XRSIM_DIR overrides the install folder (the one with meta_openxr_simulator.json).
set -euo pipefail

project_dir="$1"
flutter="$2"
shift 2

dir="${XRSIM_DIR:-}"
if [ -z "$dir" ]; then
    for root in "/c/Program Files/MetaXRSimulator" "/d/Program Files/MetaXRSimulator" \
        "${LOCALAPPDATA:-}/MetaXRSimulator"; do
        found=$(ls -1d "$root"/v* 2>/dev/null | sort -V | tail -n 1 || true)
        if [ -n "$found" ]; then
            dir="$found"
            break
        fi
    done
fi
if [ -z "$dir" ] || [ ! -f "$dir/meta_openxr_simulator.json" ]; then
    echo "Meta XR Simulator not found: install it (metavr tools install xrsim) or set XRSIM_DIR" >&2
    exit 1
fi

if ! tasklist //FI "IMAGENAME eq MetaXRSimulator.exe" 2>/dev/null | grep -qi MetaXRSimulator; then
    echo "Starting Meta XR Simulator from $dir"
    (cd "$dir" && cmd //c start "" MetaXRSimulator.exe)
fi

# The OpenXR loader needs a Windows path; `pwd -W` gives one in Git Bash
# (D:/Program Files/...), without needing cygpath on PATH.
win_dir=$(cd "$dir" && pwd -W 2>/dev/null || pwd)
export XR_RUNTIME_JSON="$win_dir/meta_openxr_simulator.json"
echo "XR_RUNTIME_JSON=$XR_RUNTIME_JSON"

cd "$project_dir"
# --enter-vr (lib/main.dart) turns VR mode on at start, so the app shows in
# the simulator without clicking the title-bar headset button.
exec "$flutter" run -d windows --dart-entrypoint-args=--enter-vr "$@"
