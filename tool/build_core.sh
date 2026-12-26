#!/usr/bin/env bash
# Builds the VPN core for Android and downloads its routing data into the app.
# Needs Go, the Android SDK with an NDK, curl and unzip.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/app/android/app"
abis="${KITSUNE_ABIS:-android/arm64,android/arm,android/amd64}"

"$root/tool/fetch_geodata.sh" "$app/src/main/assets/geo"

cd "$root/core"
GOBIN="$(mktemp -d)"
export GOBIN PATH="$GOBIN:$PATH"
go install golang.org/x/mobile/cmd/gomobile golang.org/x/mobile/cmd/gobind
mkdir -p "$app/libs"
gomobile bind -v -target="$abis" -androidapi 24 -javapkg=io.github.prizraknight.kitsune.core \
  -trimpath -ldflags='-s -w -buildid= -checklinkname=0 -extldflags=-Wl,-z,max-page-size=16384' \
  -o "$app/libs/kitsune-core.aar" ./bridge
rm -f "$app/libs/kitsune-core-sources.jar"
ls -l "$app/libs"
