#!/bin/bash
# Redraws GomaTask's pictures (preview.png and docs/screenshots/) from the app's
# own screens, fed an invented computer, in a sandbox that can't see the real
# home folder or network. Needs bubblewrap, ImageMagick and rsvg-convert.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cmake -S "$root" -B "$root/build" >/dev/null
cmake --build "$root/build" --target gomatask_shots -j"$(nproc)" >/dev/null
python3 "$here/data.py" "$work"
"$here/render.sh" "$work" catppuccin "$work/raw/catppuccin" overview processes gpu memory history lookup settings
for theme in tokyo-night gruvbox rose-pine catppuccin-latte; do
  "$here/render.sh" "$work" "$theme" "$work/raw/$theme" overview
done
python3 "$here/compose.py" "$work"
mkdir -p "$root/docs/screenshots"
cp "$work/final/preview.png" "$root/preview.png"
cp "$work"/final/{overview,processes,charts,history,tools,themes}.png "$root/docs/screenshots/"
[[ -z ${1:-} ]] || cp -r "$work/raw" "$1"
echo "Updated preview.png and docs/screenshots/"
