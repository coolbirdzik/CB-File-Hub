#!/usr/bin/env bash
# Print the serial of the adb device to use: `pick_adb_device.sh [serial]`.
# A serial passed in is returned as is, a single connected device is picked
# automatically, and several devices show a numbered menu (on stderr, so that
# `serial=$(...)` captures only the serial).
set -euo pipefail

if [ -n "${1:-}" ]; then
    echo "$1"
    exit 0
fi

# adb.exe ends lines with CRLF.
list=$(adb devices -l | tr -d '\r' | tail -n +2)

serials=()
labels=()
unauthorized=0
while read -r serial state rest; do
    case "$state" in
        device)
            serials+=("$serial")
            model=$(sed -n 's/.*model:\([^ ]*\).*/\1/p' <<<"$rest")
            labels+=("$serial  ${model:-unknown model}")
            ;;
        unauthorized) unauthorized=1 ;;
    esac
done <<<"$list"

if [ ${#serials[@]} -eq 0 ]; then
    echo "No adb device available." >&2
    if [ "$unauthorized" -eq 1 ]; then
        echo "Put the headset on and accept \"Allow USB debugging\", then run again." >&2
    else
        echo "Check developer mode and that the USB cable carries data, or use 'adb connect <ip>:5555'." >&2
    fi
    exit 1
fi

if [ ${#serials[@]} -eq 1 ]; then
    echo "Using ${labels[0]}" >&2
    echo "${serials[0]}"
    exit 0
fi

PS3="Device number: "
select label in "${labels[@]}"; do
    if [ -n "$label" ]; then
        echo "${serials[$((REPLY - 1))]}"
        exit 0
    fi
done
echo "No device selected." >&2
exit 1
