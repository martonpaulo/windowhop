#!/usr/bin/env bash
# Renders design/social-card/social-card.html to site/social-card.jpg (1200x630, JPEG q92, 4:4:4).
# Needs Node, ImageMagick and Workbench's headless browser script (HEADLESS names another copy).
set -euo pipefail
cd "$(dirname "$0")/.."
size=1200x630
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
node "${HEADLESS:-$HOME/.claude/skills/bench-owner-inbox/scripts/headless.mjs}" screenshot \
  "file://$PWD/design/social-card/social-card.html" "$tmp/card.png" --width "${size%x*}" --height "${size#*x}" >/dev/null
magick "$tmp/card.png" -strip -quality 92 -sampling-factor 4:4:4 -interlace Plane site/social-card.jpg
