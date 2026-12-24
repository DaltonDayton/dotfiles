#!/usr/bin/env bash
# The cheatsheet's feature tour against the live keymaps of this machine's
# Neovim: a key features.lua lists that no longer exists fails here. It reads
# the real config and plugins, and keeps its own state (shada, logs) in a temp
# directory. Skipped where this repo's nvim config is not the one installed.
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
[[ ~/.config/nvim -ef $repo/features/nvim/files/.config/nvim ]] && command -v nvim >/dev/null ||
  { echo "skip nvim cheatsheet (nvim feature not applied here)"; exit 0; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
out=$(XDG_STATE_HOME=$tmp nvim -i NONE --headless "$repo/README.md" +'Cheatsheet check' +qa 2>&1)
if [[ $out == *"cheatsheet ok"* ]]; then echo "ok   $out"; else echo "FAIL cheatsheet (fix features.lua or the map, then :Cheatsheet check)"; echo "$out"; exit 1; fi
