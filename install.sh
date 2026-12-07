#!/usr/bin/env bash
# Build GomaTask, install it for this user and put its widget on the bar.
# Safe to run again to update. `./install.sh --remove` takes it all out.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

id=ggenie.gomatask
plugins="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins"
prefix="$HOME/.local"

if [[ ${1:-} == --remove ]]; then
  if command -v omarchy >/dev/null && [[ -d $plugins/$id ]]; then
    omarchy plugin remove "$id" --yes
  fi
  if [[ -f build/install_manifest.txt ]]; then
    xargs -d '\n' rm -f -- < build/install_manifest.txt
  else
    rm -f "$prefix/bin/gomatask" "$prefix/share/applications/gomatask.desktop" \
      "$prefix/share/icons/hicolor/scalable/apps/gomatask.svg"
  fi
  echo "Removed. Settings (~/.config/gomatask) and history (~/.local/state/gomatask) were kept."
  exit 0
fi

missing=()
for package in base-devel cmake qt6-base qt6-declarative qt6-svg; do
  pacman -Qq "$package" >/dev/null 2>&1 || pacman -Qqg "$package" >/dev/null 2>&1 || missing+=("$package")
done
if ((${#missing[@]})); then
  echo "Installing what the build needs: ${missing[*]}"
  omarchy-pkg-add "${missing[@]}"
fi

echo "Building…"
bin/build >/dev/null
cmake --install build --prefix "$prefix" >/dev/null
echo "Installed the app to $prefix/bin/gomatask"

if ! command -v omarchy >/dev/null; then
  echo "This isn't Omarchy, so there is no bar widget to add."
  exit 0
fi
mkdir -p "$plugins/$id"
cp -r plugin/. "$plugins/$id/"
omarchy-shell shell rescanPlugins >/dev/null
sleep 2
if omarchy plugin list | grep -qE "^$id +enabled"; then
  # An update: the running shell still holds the old code.
  omarchy restart shell >/dev/null 2>&1
  echo "Updated the bar widget."
else
  omarchy plugin enable "$id"
  echo "Added the bar widget."
fi
