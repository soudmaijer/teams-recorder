#!/usr/bin/env bash
# Builds build/Teams Recorder.app from the Swift package.
#   ./scripts/build-app.sh            app for this Mac's architecture
#   ./scripts/build-app.sh universal  app for Apple Silicon and Intel
#
# Signs with the local certificate "Teams Recorder Local Signing" when it is in the keychain
# (see scripts/create-signing-certificate.sh), so macOS keeps its permissions across rebuilds.
# Without it the app is signed ad hoc, and macOS asks for every permission again after each build.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Teams Recorder.app"
BINARY="build/TeamsRecorder"
mkdir -p build

build_for() {
    # `set -e` does not work inside $(...): without this a failed build would ship the previous binary.
    swift build -c release --triple "$1-apple-macosx15.0" >&2 || return 1
    echo "$(swift build -c release --triple "$1-apple-macosx15.0" --show-bin-path)/TeamsRecorder"
}

if [[ "${1:-}" == "universal" ]]; then
    ARM=$(build_for arm64); cp "$ARM" build/TeamsRecorder-arm64
    INTEL=$(build_for x86_64); cp "$INTEL" build/TeamsRecorder-x86_64
    lipo -create build/TeamsRecorder-arm64 build/TeamsRecorder-x86_64 -output "$BINARY"
    rm build/TeamsRecorder-arm64 build/TeamsRecorder-x86_64
else
    cp "$(build_for "$(uname -m)")" "$BINARY"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Helpers"
# Copied as it is, never built or signed again: macOS ties the Keychain permission to this exact binary.
cp Resources/TeamsRecorderKeychain "$APP/Contents/Helpers/TeamsRecorderKeychain"
mv "$BINARY" "$APP/Contents/MacOS/TeamsRecorder"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/Localization/*.lproj "$APP/Contents/Resources/"
# The app shows what an update brought from its own copy of the changelog.
cp CHANGELOG.md "$APP/Contents/Resources/CHANGELOG.md"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

DEFAULT_IDENTITY="Teams Recorder Local Signing"
if [[ -z "${SIGN_IDENTITY:-}" ]] && security find-identity -p codesigning | grep -q "$DEFAULT_IDENTITY"; then
    SIGN_IDENTITY="$DEFAULT_IDENTITY"
fi
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/TeamsRecorder"))"
