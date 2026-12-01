#!/bin/bash
# Renders brand/social-preview.html to docs/img/social-preview.png (2560x1280, GitHub's
# 1280x640 at 2x) with headless Chrome, as tools/icon.sh does. Needs network for the Geist font.
# Upload the PNG in GitHub: Settings > General > Social preview.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d)
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=2 --window-size=1280,640 --virtual-time-budget=8000 \
  --allow-file-access-from-files --user-data-dir="$T/prof" --screenshot="$T/out.png" \
  "file://$PWD/brand/social-preview.html" >/dev/null 2>&1 &
CP=$!
for _ in $(seq 1 60); do [ -s "$T/out.png" ] && break; sleep 0.5; done
sleep 1; kill $CP 2>/dev/null || true  # headless Chrome does not always exit on its own
[ -s "$T/out.png" ] || { echo "render failed" >&2; exit 1; }
mv "$T/out.png" docs/img/social-preview.png
rm -rf "$T"
sips -g pixelWidth -g pixelHeight docs/img/social-preview.png | tail -2
