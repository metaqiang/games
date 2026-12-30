#!/bin/sh
set -eu
cd "$(dirname "$0")/../game"
fonts=../../borrowed-moonlight/game/assets/fonts
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
cat ./*.gd >"$tmp"
pyftsubset "$fonts/ark_pixel_12px_zh_cn.ttf" --text-file="$tmp" --unicodes="U+0020-007E" --output-file=fallback.ttf --no-recalc-timestamp --name-IDs='*'
cp "$fonts/LICENSE-OFL.txt" .
