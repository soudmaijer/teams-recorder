#!/usr/bin/env bash
# Installs the latest Teams Recorder into /Applications.
#   curl -fsSL https://raw.githubusercontent.com/soudmaijer/teams-recorder/main/install.sh | bash
# Downloaded with curl, the app gets no quarantine flag, so macOS opens it without the "not opened" dialog.
set -euo pipefail

REPO="soudmaijer/teams-recorder"
APP="/Applications/Teams Recorder.app"

url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
    | grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -1 | sed 's/.*"\(https[^"]*\)"/\1/')
[[ -n "$url" ]] || { echo "No DMG found in the latest release." >&2; exit 1; }

work=$(mktemp -d)
trap 'hdiutil detach "$work/mount" -quiet 2>/dev/null || true; rm -rf "$work"' EXIT

echo "Downloading $(basename "$url")…"
curl -fsSL "$url" -o "$work/TeamsRecorder.dmg"
hdiutil attach "$work/TeamsRecorder.dmg" -nobrowse -quiet -mountpoint "$work/mount"

osascript -e 'quit app "Teams Recorder"' 2>/dev/null || true
rm -rf "$APP"
ditto "$work/mount/Teams Recorder.app" "$APP"
echo "Installed $APP"
open "$APP"
