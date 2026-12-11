#!/bin/bash
# Builds Fractions and installs it in /Applications, replacing the copy that's there.
#
#     Scripts/install.sh            build, sign, install and open
#     Scripts/install.sh --no-open  the same, without opening it
#
# The build is signed with a development certificate when the keychain has one, so macOS
# sees every build as the same app and the Accessibility permission is given only once.
# Without one it is signed ad hoc, and the permission has to be given again after each
# install (remove Fractions from the list in Privacy & Security › Accessibility and add
# it back). CODESIGN_IDENTITY chooses a certificate by name or hash.
set -euo pipefail
cd "$(dirname "$0")/.."

# Built outside the project folder, so Spotlight never finds a second Fractions there.
BUILD_DIR="${BUILD_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/fractions-build.XXXXXX")}"
APP="$BUILD_DIR/Build/Products/Release/Fractions.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

xcodegen generate --quiet
xcodebuild -project Fractions.xcodeproj -scheme Fractions -configuration Release \
    -derivedDataPath "$BUILD_DIR" build -quiet

IDENTITY="${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ { print $2; exit }')}"
if [ -z "$IDENTITY" ]; then
    echo "No development certificate found: signing ad hoc." >&2
    IDENTITY=-
fi
# From the inside out: the MCP server that goes in the app, then the app around it.
codesign --force --sign "$IDENTITY" --identifier com.sebastian.Fractions.mcp "$APP/Contents/MacOS/fractions-mcp"
codesign --force --sign "$IDENTITY" "$APP"

# xcodebuild tells Launch Services about what it builds; forget that copy.
"$LSREGISTER" -u "$APP" 2>/dev/null || true

pkill -x Fractions 2>/dev/null || true
rm -rf /Applications/Fractions.app
mv "$APP" /Applications/Fractions.app
"$LSREGISTER" -f /Applications/Fractions.app

echo "Installed /Applications/Fractions.app"
if [ "${1:-}" != "--no-open" ]; then
    open /Applications/Fractions.app
fi
