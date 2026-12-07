#!/usr/bin/env bash
# Points the Homebrew cask at a released version: ./scripts/update-cask.sh 0.1.20
# Run after `gh release create`. Needs the tap checked out next to this repo (../homebrew-tap).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$1"
DMG="build/TeamsRecorder-$VERSION.dmg"
CASK="../homebrew-tap/Casks/teams-recorder.rb"
[[ -f "$DMG" ]] || { echo "Missing $DMG: run ./scripts/make-dmg.sh $VERSION first." >&2; exit 1; }

SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
git -C ../homebrew-tap commit -qam "chore: teams-recorder $VERSION"
git -C ../homebrew-tap push -q
echo "Cask points at $VERSION ($SHA)"
