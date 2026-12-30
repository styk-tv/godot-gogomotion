#!/bin/bash
# Draws store/thumbnail.jpg from store/thumbnail.svg. Needs Chrome and ffmpeg (CHROME says where).
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
{ echo "<!DOCTYPE html><base href=\"file://$PWD/\"><style>body { margin: 0; } svg { display: block; }</style>"; cat thumbnail.svg; } > "$work/page.html" # inside a page the font is loaded
"${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}" --headless=new --disable-gpu --hide-scrollbars --no-first-run --allow-file-access-from-files \
	--user-data-dir="$work/chrome" --force-device-scale-factor=1 --virtual-time-budget=4000 --window-size=1920,1280 --screenshot="$work/all.png" "file://$work/page.html" 2> /dev/null
ffmpeg -v error -y -i "$work/all.png" -vf "crop=1920:1080:0:0,format=yuvj444p" -q:v 2 thumbnail.jpg
