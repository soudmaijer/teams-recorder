#!/usr/bin/env bash
# Builds Resources/TeamsRecorderKeychain, the program that reads the API keys from the Keychain.
# Normally NEVER needed: the binary is in git on purpose. macOS ties "Always Allow" to this exact binary,
# so a rebuild makes it ask every user for every key again. See KeychainHelper/main.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=Resources/TeamsRecorderKeychain
if [[ -e "$OUT" && "${1:-}" != "--ask-everyone-again" ]]; then
    echo "$OUT exists. Rebuilding makes macOS ask every user again; pass --ask-everyone-again to do it." >&2
    exit 1
fi
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macosx15.0" KeychainHelper/*.swift -o "$WORK/$arch"
done
lipo -create "$WORK/arm64" "$WORK/x86_64" -output "$OUT"
# Hardened runtime: no other program can load code into it.
codesign --force --options runtime --identifier nl.sourcelabs.teamsrecorder.keychain --sign "Teams Recorder Local Signing" "$OUT"
echo "Built $OUT ($(lipo -archs "$OUT"))"
