# Hyprland features, live

A feature's `hypr.lua` is linked to `~/.config/hypr/features/<name>.lua` and loaded by one
line in Omarchy's `hyprland.lua`. Because linked files are live, an edit in the repo is
already what the running session reads on its next reload. This recipe checks the real
session and changes nothing in it.

## Sub-features

- `hypr-loader` `hyprland.lua` holds the loader line exactly once.
- `hypr-linked` every enabled feature with a `hypr.lua` has its link, and no dropped feature does.
- `hypr-clean` the running session reports no config errors.
- `hypr-bind` a key a feature binds is registered with the expected dispatcher.

## How to get to it (user POV)

- Edit `features/<name>/hypr.lua`, then `hyprctl reload && hyprctl configerrors`.
- `./install.sh` after adding or dropping a feature that ships a `hypr.lua` (it reloads once).
- Press the key.

## Driving it with read-only commands

Preconditions:

- A Hyprland session is running: `ls "$XDG_RUNTIME_DIR/hypr"` lists one instance.
- `export HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" | head -1)` in the same command as each `hyprctl` call.

- **Loader.** `grep -c -- '-- dotfiles$' ~/.config/hypr/hyprland.lua`. Prints `1`.
- **Links.** `for f in $(grep -v '^ *#' profiles/$(cat ~/.local/state/dotfiles/profile)); do [ -f features/$f/hypr.lua ] && readlink ~/.config/hypr/features/$f.lua; done`. One path per feature, each ending `features/<name>/hypr.lua`; `ls ~/.config/hypr/features/` has no extra file.
- **Errors.** `hyprctl configerrors`. Empty output or `no errors`.
- **Bind.** `hyprctl binds -j | jq -r '.[] | "\(.modmask) \(.key) \(.dispatcher) \(.arg)"' | grep -i '<key>'`. The row for the key the feature binds.
- **Syntax before a reload.** `luac -p features/<name>/hypr.lua`. Exit `0`. It parses only; Omarchy's `o.*` and `hl.*` calls are not checked.

## Gotchas

- `Hyprland --verify-config -c ~/.config/hypr/hyprland.lua` segfaults on this setup (observed 2026-12-25, core dump, live session unaffected). Do not use it.
- `hyprctl configerrors` reflects the last reload. After an edit, the session has not read the file until `hyprctl reload`, which acts on the user's desktop: ask first.
- An agent shell has no `HYPRLAND_INSTANCE_SIGNATURE`; without the export, `hyprctl` says Hyprland is not running.
- Whether a key press does the right thing on screen is the user's to report. A bind row proves registration only.
- The sandbox cannot cover this: its installer run never reloads Hyprland.
