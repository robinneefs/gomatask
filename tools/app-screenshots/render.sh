#!/bin/bash
# render.sh WORK THEME OUT scene... — in a sandbox without the real home or network.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
work=$1 theme=$2 out=$3; shift 3
mkdir -p "$out" "$work/current/theme"
cp "/usr/share/omarchy/themes/$theme/colors.toml" "$work/current/theme/colors.toml"
[[ ! -f /usr/share/omarchy/themes/$theme/light.mode ]] || touch "$work/current/theme/light.mode"
printf 'root:x:0:0::/root:/bin/sh\nalex:x:%s:%s::/home/alex:/bin/sh\n' "$(id -u)" "$(id -g)" > "$work/passwd"
bwrap --unshare-all --die-with-parent --ro-bind /usr /usr --ro-bind /etc /etc --ro-bind "$work/passwd" /etc/passwd \
  --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib /lib64 --proc /proc --dev /dev --tmpfs /tmp --tmpfs /home \
  --bind "$work" /work --ro-bind "$work/home" /home/alex --ro-bind "$root/build/gomatask_shots" /shots --bind "$out" /out \
  --clearenv --setenv HOME /home/alex --setenv XDG_RUNTIME_DIR /tmp --setenv PATH /usr/bin --setenv LANG en_US.UTF-8 --setenv XDG_CACHE_HOME /tmp \
  --setenv QT_QPA_PLATFORM offscreen --setenv QT_SCALE_FACTOR "${SHOTS_SCALE:-2}" --setenv SHOTS_SIZES "${SHOTS_SIZES:-}" \
  /shots /work /work/current /out "$@"
rm -f "$work/current/theme/light.mode"
