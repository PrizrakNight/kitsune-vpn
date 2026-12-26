#!/usr/bin/env bash
# Downloads the geoip.dat and geosite.dat of the pinned Xray release into a directory and writes
# the version of the release next to them.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
target="${1:?usage: fetch_geodata.sh <directory>}"
version="$(sed -n 's/^XRAY_VERSION=.*\(v[0-9.]*\).*/\1/p' "$root/server/kitsune-setup.sh" | head -n1)"
archive="$(mktemp)"
trap 'rm -f "$archive"' EXIT

curl -fsSL --retry 5 --retry-all-errors -o "$archive" \
  "https://github.com/XTLS/Xray-core/releases/download/$version/Xray-linux-64.zip"
mkdir -p "$target"
unzip -oq "$archive" geoip.dat geosite.dat -d "$target"
echo "$version" >"$target/version"
