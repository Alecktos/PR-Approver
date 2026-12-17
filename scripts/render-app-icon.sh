#!/usr/bin/env bash
# Renders Design/AppIcon.svg into every size of the app's AppIcon asset.
# Needs rsvg-convert (brew install librsvg).
set -euo pipefail

cd "$(dirname "$0")/.."

readonly SOURCE="Design/AppIcon.svg"
readonly ICONSET="PR Approver/Resources/Assets.xcassets/AppIcon.appiconset"

for points in 16 32 128 256 512; do
  rsvg-convert -w "$points" -h "$points" "$SOURCE" -o "$ICONSET/icon_${points}x${points}.png"
  rsvg-convert -w $((points * 2)) -h $((points * 2)) "$SOURCE" -o "$ICONSET/icon_${points}x${points}@2x.png"
done
