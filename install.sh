#!/usr/bin/env bash
# Build GomaTask and install it for this user. Safe to run again to update.
# `./install.sh --remove` takes it out. The bar widget is GomaBar, a separate plugin.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$here/plugin/build-plugin" gomatask "$here" ${1:+"$1"}
