#!/usr/bin/env bash
# Builds a universal app (Apple Silicon and Intel) and packs it into build/TeamsRecorder-<version>.dmg.
#   ./scripts/make-dmg.sh 0.1.0
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?Usage: $0 <version>}"

# Opens the real floating recorder panel with demo data; a release stops if it crashes or has no size.
swift build -q
.build/debug/TeamsRecorder --check-floating
# Writes audio in every format a microphone can report, and reads it back.
.build/debug/TeamsRecorder --check-audio-formats
# Saves a key with one version of a made-up app and reads it with the next, without a Keychain prompt.
./scripts/check-keychain-helper.sh

plutil -replace CFBundleShortVersionString -string "$VERSION" Resources/Info.plist
# The same build number: the About panel then shows "0.9.5" instead of "0.9.5 (1)".
plutil -replace CFBundleVersion -string "$VERSION" Resources/Info.plist
./scripts/build-app.sh universal

STAGING=$(mktemp -d)
trap 'rm -rf "$STAGING"' EXIT
cp -R "build/Teams Recorder.app" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

DMG="build/TeamsRecorder-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -volname "Teams Recorder" -srcfolder "$STAGING" -format UDZO -quiet "$DMG"
echo "Created $DMG"
