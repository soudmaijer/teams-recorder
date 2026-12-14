#!/bin/bash
# Builds Resources/AppIcon.icns from scripts/make-icon.swift (graphite by default). Run after changing the icon.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK=$(mktemp -d)
swift scripts/make-icon.swift "$WORK/icon.png" "${1:-graphite}"
sips -z 1024 1024 "$WORK/icon.png" --out "$WORK/icon.png" >/dev/null
SET="$WORK/AppIcon.iconset"
mkdir "$SET"
for size in 16 32 128 256 512; do
  sips -z $size $size "$WORK/icon.png" --out "$SET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$WORK/icon.png" --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
rm -r "$WORK"
echo "Wrote Resources/AppIcon.icns"
