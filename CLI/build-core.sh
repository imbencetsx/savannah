#!/bin/bash
# Build the pinned Apache-2.0 Ardia browser commands with our local transport.
set -euo pipefail
cd "$(dirname "$0")/.."
rev=0d2f6f8b5495c80d372cd9b2d665e331a870151c # cli-v0.11.0
arch=${1:-$(uname -m)}
out="$PWD/.build/agent-$arch"
case $arch in arm64) target=arm64;; x86_64) target=x64;; *) exit 1;; esac
key=$(cat CLI/build-core.sh CLI/patch-core.py CLI/socket.ts $(find CLI/skill -name '*.md' | sort) | shasum -a 256)
if [[ ! -x "$out/savannah-core" || ! -f "$out/ardia-libc.so" || "$(cat "$out/key" 2>/dev/null || true)" != "$key" ]]; then
  mkdir -p "$out"
  repo="$PWD/.build/agent-upstream"
  if ! git -C "$repo" cat-file -e "$rev^{commit}" 2>/dev/null; then
    git init -q "$repo"
    git -C "$repo" fetch -q --depth=1 https://github.com/ardia-browser/plugins.git "$rev"
  fi
  temp=$(mktemp -d "$out/src.XXXXXXXX")
  trap 'rm -rf "$temp"' EXIT
  git -C "$repo" archive "$rev" plugins/cli/ts | tar -xf - -C "$temp"
  src="$temp/plugins/cli/ts"
  python3 -I CLI/patch-core.py "$src"
  sh "$src/scripts/build.sh" --bun-only --target "bun-darwin-$target" --out "$out/savannah-core" --version 0.11.0
  cp "$src/vendor/axe-core-LICENSE" "$out/"
  echo "$key" > "$out/key"
fi
if [[ -n ${2:-} ]]; then
  app="$2/Contents"
  mkdir -p "$app/Helpers"
  cp "$out/axe-core-LICENSE" "$app/Resources/CLI/"
  for file in savannah-core ardia-libc.so; do
    cp "$out/$file" "$app/Helpers/"
    if [[ -n ${3:-} && $3 != - ]]; then
      options=(--timestamp --options runtime)
      if [[ $file == savannah-core ]]; then options+=(--entitlements CLI/core.entitlements); fi
      codesign --force "${options[@]}" --sign "$3" "$app/Helpers/$file"
    else
      codesign --force --sign - "$app/Helpers/$file"
    fi
  done
fi
