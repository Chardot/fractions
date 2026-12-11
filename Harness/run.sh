#!/bin/bash
# Builds the harness from the app's sources and runs its checks.
#
#     Harness/run.sh                 move windows and press a shortcut
#     Harness/run.sh render <folder> draw the settings panes, the panel and the pictures
#     Harness/run.sh settings <folder>  the settings window, tab by tab
#     Harness/run.sh front           what the shortcuts would act on right now
#     Harness/run.sh menu            the menu bar menu, as text
#     Harness/run.sh mcp             place windows through the MCP server, as an agent would
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${BUILD_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/fractions-harness.XXXXXX")}"
swiftc -O Harness/target.swift -o "$OUT/target"
# Every source of the app but its entry point, which the harness replaces.
swiftc -swift-version 5 -target arm64-apple-macos14.0 \
    $(ls Fractions/*.swift | grep -v '/main.swift$') Shared/*.swift Harness/main.swift Harness/mcp.swift -o "$OUT/harness"
trap 'pkill -f "$OUT/target" 2>/dev/null || true' EXIT
if [ $# -eq 0 ]; then
    "$OUT/harness" move "$OUT/target"
    "$OUT/harness" hotkey
elif [ "$1" = mcp ]; then
    # The MCP server finds its app by the bundle it's in: it gets one whose identifier is the
    # harness's, so that it asks the harness and never the Fractions that's installed.
    BUNDLE="$OUT/Harness.app/Contents"
    mkdir -p "$BUNDLE/MacOS"
    swiftc -swift-version 5 -target arm64-apple-macos14.0 -O FractionsMCP/*.swift Shared/*.swift -o "$BUNDLE/MacOS/fractions-mcp"
    cat > "$BUNDLE/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.sebastian.FractionsHarness</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0</string>
</dict></plist>
PLIST
    "$OUT/harness" mcp "$OUT/target" "$BUNDLE/MacOS/fractions-mcp"
else
    "$OUT/harness" "$@"
fi
