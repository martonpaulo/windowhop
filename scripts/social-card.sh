#!/usr/bin/env bash
# Renders design/social-card/social-card.html to site/social-card.jpg (1200x630, JPEG q92, 4:4:4).
# Needs Node and ImageMagick. The card's fonts are files that its HTML loads.
# When the pinned browser build is missing, the script stops and prints the one command that installs it.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if ! npx --yes playwright@1.63.0 screenshot --viewport-size="1200,630" \
  "file://$PWD/design/social-card/social-card.html" "$tmp/card.png" >/dev/null 2>"$tmp/err"; then
  cat "$tmp/err" >&2
  if grep -q "Executable doesn't exist" "$tmp/err"; then
    echo "social-card.sh: the pinned browser build is missing. Install it, then run this again:" >&2
    echo "  npx --yes playwright@1.63.0 install --only-shell chromium" >&2
  fi
  exit 1
fi
magick "$tmp/card.png" -strip -quality 92 -sampling-factor 4:4:4 -interlace Plane site/social-card.jpg
