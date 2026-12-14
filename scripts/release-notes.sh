#!/bin/bash
# Prints the GitHub release notes of a version from CHANGELOG.md: its bullets and a link to the whole changelog.
# Usage: scripts/release-notes.sh 0.9.0 > notes.md   (fails when the version has no entry)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$1"
awk -v v="$VERSION" '
  /^## / { inside = ($2 == v) ; next }
  inside && /^- / { print; found = 1 }
  END { if (!found) exit 1 }
' CHANGELOG.md || { echo "CHANGELOG.md has no entry for $VERSION" >&2; exit 1; }
echo
echo "Alle wijzigingen: [CHANGELOG.md](https://github.com/soudmaijer/teams-recorder/blob/main/CHANGELOG.md)"
