# Apply a profile

`./install.sh` reads the machine's profile and, for each feature it lists, installs
missing packages, links the feature's files into the home (moving any real file aside),
adds the Hyprland loader line once, and runs the feature's `setup`. A second run changes
and prints nothing.

## Sub-features

- `apply-first` a first run names the profile and applies every listed feature.
- `apply-links` each file under `files/` and each `hypr.lua` becomes a symlink; `linkdirs` entries link as one directory.
- `apply-backup` a real file in a link's way is kept as `<path>.bak.<epoch>`.
- `apply-packages` missing `packages`/`aur` entries go through `omarchy pkg add` / `omarchy pkg aur add` and are recorded per feature.
- `apply-setup` each `setup` runs with the helpers, and its changes are announced.
- `apply-rerun` a rerun is silent and exits 0.
- `apply-log` every announced line is also in `install.log`, under one header per run.

## How to get to it (user POV)

- `~/dotfiles/install.sh` on a new machine, choosing a profile at the prompt.
- `./install.sh --profile <name>` to name it.
- `./install.sh` afterwards, with no arguments.

## Driving it with verify

Preconditions:

- A new run; `$V doctor "$RUN"` passes.
- For `apply-rerun` on a real profile, `$V byhand "$RUN"` has run (see Gotchas).

- **Before.** `$V snapshot "$RUN" apply-before`. No links, empty state.
- **First run, real profile.** `$V install "$RUN" --profile desktop` (and again in a new run with `laptop`). Exit `0`; the transcript starts with `profile set to desktop`, then the loader line `added to …/hyprland.lua: … -- dotfiles`, then `linked`, `backed up` and `run:` lines per feature.
- **First run, prompt entry.** In a new run, `printf 'laptop\n' > "$RUN/sandbox/fake/gum-answer"`, then `$V sh "$RUN" apply-prompt -- ./install.sh`. `profile set to laptop`.
- **State.** `$V snapshot "$RUN" apply-after`, then `diff "$RUN"/evidence/apply-{before,after}.snapshot`. Every `linked` path appears under `links into the sandbox repo` and in `state: links`; every package from a `run: omarchy pkg add` line appears in `state: packages` under its feature and in `packages:` under `fake machine state`; `state: applied` equals the profile's features, sorted.
- **Backup content.** `$V sh "$RUN" apply-backup -- bash -c 'cmp ~/.config/starship.toml.bak.* /usr/share/omarchy/config/starship.toml && readlink ~/.config/starship.toml'`. Exit `0` and a path under `RUN/sandbox/repo/features/basics/`.
- **Rerun.** `$V install "$RUN"`. Exit `0` and no lines between the command and `exit: 0`, apart from those under Gotchas.
- **Log.** `$V sh "$RUN" apply-log -- bash -c 'grep -c "^== " "$XDG_STATE_HOME/dotfiles/install.log"'`. One header per run that printed something.

## Gotchas

- The stock `~/.config/omarchy/extensions/omarchy-menu.jsonc` is a template of `//` comment lines. The first `menu: set` line rewrites it as plain JSON without them; `tests/menu.sh` covers the shapes. The sandbox seeds the home from `/usr/share/omarchy/config`; that a real Omarchy install seeds `~/.config` the same way is assumed, not observed.
- Without `byhand`, every run repeats three notes: no Battle.net prefix, no `~/.config/nightlight/location`, no `~/.ssh/pve.local`. They are correct for a machine that lacks those files.
- `dictation` prints `run: omarchy default dictation hex` and `note: Hex isn't installed…` on every sandbox run, because the fake does not install Hex. The Hex branch of that setup is covered by `tests/dictation.sh`, not here.
- Features whose setup starts with `command -v claude` (`agent-browser`, `claude-settings`, `pstack`, part of `agent-rules`) do nothing in the sandbox: no harness is on its `PATH`.
- `desktop-extras` and `lid-hibernate` compare against the real `/etc`. On a machine that already has those files they print nothing; elsewhere they log `run: sudo …`, which the fake records without executing.
- The sandbox repo has no `.git`, so the `core.hooksPath` step never runs here.
- Hyprland is not reloaded: `HYPRLAND_INSTANCE_SIGNATURE` is unset in the sandbox. See `hyprland-live.md`.
