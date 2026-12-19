#!/usr/bin/env bash
# Copies the server scripts into the app bundle (app/assets/server/).
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
target="$root/app/assets/server"

mkdir -p "$target"
rm -f "$target"/*.sh
cp "$root"/server/*.sh "$target"/
echo "Synced $(find "$target" -name '*.sh' | wc -l) scripts to app/assets/server/"
