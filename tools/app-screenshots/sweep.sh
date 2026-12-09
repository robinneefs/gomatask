#!/bin/bash
# sweep.sh [OUT] — draws every tab at many window sizes on an awkward invented
# computer, and lists whatever overlaps or spills. Pictures go to OUT.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
out=${1:-$(mktemp -d)}
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cmake -S "$root" -B "$root/build" >/dev/null
cmake --build "$root/build" --target gomatask_shots -j"$(nproc)" >/dev/null
export SHOTS_SCALE=1
export SHOTS_SIZES=${SHOTS_SIZES:-360x640,420x900,480x1040,560x700,640x1040,720x520,800x900,880x700,960x1040,1000x600,1056x1880,1280x800,1900x1040,1900x520}
failed=0
for density in true false; do
  python3 "$here/data.py" "$work"
  python3 "$here/stress.py" "$work"
  sed -i "s/^compact=.*/compact=$density/" "$work/settings.ini"
  name=$([[ $density == true ]] && echo compact || echo roomy)
  "$here/render.sh" "$work" catppuccin "$out/$name" overview processes cpu memory gpu disk network history startup services specs drawer settings lookup runner help \
    | sed "s/^/$name /" | tee "$out/$name.txt"
  [[ ! -s $out/$name.txt ]] || failed=1
done
echo "Pictures in $out"
exit $failed
