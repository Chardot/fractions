#!/bin/bash
# Builds the harness from the app's sources and runs its checks.
#
#     Harness/run.sh                 move windows and press a shortcut
#     Harness/run.sh render <folder> draw the settings panes, the panel and the pictures
#     Harness/run.sh settings <folder>  the settings window, tab by tab
#     Harness/run.sh front           what the shortcuts would act on right now
#     Harness/run.sh menu            the menu bar menu, as text
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${BUILD_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/fractions-harness.XXXXXX")}"
swiftc -O Harness/target.swift -o "$OUT/target"
# Every source of the app but its entry point, which the harness replaces.
swiftc -swift-version 5 -target arm64-apple-macos14.0 \
    $(ls Fractions/*.swift | grep -v '/main.swift$') Harness/main.swift -o "$OUT/harness"
trap 'pkill -f "$OUT/target" 2>/dev/null || true' EXIT
if [ $# -eq 0 ]; then
    "$OUT/harness" move "$OUT/target"
    "$OUT/harness" hotkey
else
    "$OUT/harness" "$@"
fi
