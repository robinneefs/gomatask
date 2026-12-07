#!/bin/bash
# Redraws GomaBar's pictures into bar/ from the widget's own code, with made-up
# readings. Needs a running Omarchy session; a small floating window shows for a
# moment, and only the widget itself is saved, never the screen.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/config" "$work/final"
for item in /usr/share/omarchy/shell/*; do
  [[ $(basename "$item") == shell.qml ]] || ln -s "$item" "$work/config/$(basename "$item")"
done

render() { # theme kind
  local home=$work/home-$1 out=$work/raw/$1-$2
  mkdir -p "$home/.local/state/omarchy/current" "$out"
  ln -sfn "/usr/share/omarchy/themes/$1" "$home/.local/state/omarchy/current/theme"
  python3 - "$here" "$work" "$1" "$2" "$out" "$root/bar" <<'PY'
import pathlib, subprocess, sys
here, work, theme, kind, out, plugin = sys.argv[1:]
plan = subprocess.check_output([sys.executable, f"{here}/scenes.py", theme, kind], text=True).strip()
qml = pathlib.Path(f"{here}/shell.qml.in").read_text()
for name, value in (("PLAN", plan), ("KIND", kind), ("OUT", out), ("PLUGIN", plugin)):
    qml = qml.replace(f"@{name}@", value)
pathlib.Path(f"{work}/config/shell.qml").write_text(qml)
PY
  rm -f "$work/log"
  local command="export HOME=${home@Q} OMARCHY_PATH=/usr/share/omarchy QT_QPA_PLATFORMTHEME= QT_STYLE_OVERRIDE=; exec timeout 40 quickshell -p ${work@Q}/config --no-color >${work@Q}/log 2>&1"
  hyprctl dispatch "hl.dsp.exec_cmd($(jq -Rn --arg c "bash -c ${command@Q}" '$c'), { float = true, no_initial_focus = true })" >/dev/null
  for _ in $(seq 80); do grep -qE "DONE|ERR " "$work/log" 2>/dev/null && break; sleep 0.5; done
  sleep 0.5
  grep -q DONE "$work/log" || { cat "$work/log" >&2; exit 1; }
}

render catppuccin bars
render catppuccin cards
for theme in catppuccin tokyo-night gruvbox rose-pine catppuccin-latte; do render "$theme" theme; done
python3 "$here/compose.py" "$work"
cp "$work/final/preview.png" "$root/bar/preview.png"
cp "$work"/final/{configurations,popup,customize,themes}.png "$root/bar/screenshots/"
echo "Updated bar/preview.png and bar/screenshots/"
