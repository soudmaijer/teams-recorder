#!/usr/bin/env bash
# Installs the latest Teams Recorder into /Applications.
#   curl -fsSL https://raw.githubusercontent.com/soudmaijer/teams-recorder/main/install.sh | bash
# Downloaded with curl, the app gets no quarantine flag, so macOS opens it without the "not opened" dialog.
set -euo pipefail

REPO="soudmaijer/teams-recorder"
APP="/Applications/Teams Recorder.app"

# The redirect of releases/latest names the newest tag; the GitHub API is rate limited without a login.
latest=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest")
tag=${latest##*/}
[[ "$tag" == v* ]] || { echo "Could not find the latest release." >&2; exit 1; }
url="https://github.com/$REPO/releases/download/$tag/TeamsRecorder-${tag#v}.dmg"

work=$(mktemp -d)
trap 'hdiutil detach "$work/mount" -quiet 2>/dev/null || true; rm -rf "$work"' EXIT

echo "Downloading $(basename "$url")…"
curl -fsSL "$url" -o "$work/TeamsRecorder.dmg"
hdiutil attach "$work/TeamsRecorder.dmg" -nobrowse -quiet -mountpoint "$work/mount"

# Quitting ends a running recording, so wait for the call. The audio files grow while it records.
is_recording() {
    pgrep -x TeamsRecorder >/dev/null || return 1
    [[ -n $(find "$HOME/Library/Application Support/TeamsRecorder/Recordings" -name '*.aac' -mtime -15s 2>/dev/null | head -1) ]]
}
if is_recording; then
    echo "Teams Recorder is recording a call. Waiting until it ends (Ctrl-C to cancel)…"
    while is_recording; do sleep 5; done
fi

osascript -e 'quit app "Teams Recorder"' 2>/dev/null || true
rm -rf "$APP"
ditto "$work/mount/Teams Recorder.app" "$APP"
echo "Installed $APP"
open "$APP"
