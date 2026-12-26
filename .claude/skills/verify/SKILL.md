---
name: verify
description: Drive this dotfiles repo the way its user does and capture proof. The surface is the command line (./install.sh applying a profile of features over Omarchy, ./omarchy-diff, ./omarchy-review), run inside a throwaway home with a fake Omarchy, plus read-only checks of the live Hyprland session. Use after changing install.sh, lib/helpers.sh, a feature's setup/off/files/hypr.lua, a profile, or the omarchy-* scripts, and whenever a claim like "a rerun is silent" or "dropping it undoes it" needs evidence.
---

# Verify the dotfiles installer

The app is `install.sh`: it applies `profiles/<name>` (one feature per line) to a home
directory, and undoes features dropped from the list. `omarchy-diff` and `omarchy-review`
are the other two commands. There is no server. Every drive is a short command in a
sandbox that stands in for a fresh Omarchy machine.

`tests/run` (the pre-commit hook) is the regression suite and stays the first thing to
run. This skill is for what it cannot show: the real features of a real profile going
through the real installer, with the resulting home on disk to inspect.

**Never run `./install.sh` from the real repo as a verification step.** It changes this
machine (packages, links, systemd units, bar settings), and linked files are live. If a
proof needs the real machine, say what will happen and wait for the user's go.

## Launch

```sh
V=.claude/skills/verify/verify      # from the repo root
RUN=$($V new)                       # or: $V new --profile laptop
```

`new` prints the run directory, `~/.cache/dotfiles-verify/<timestamp>.<id>/`. Shell
variables do not survive between tool calls, so keep that path and pass it to every later
command. It builds:

| Path | What it is |
|---|---|
| `RUN/sandbox/repo` | copy of the working tree (uncommitted edits included, no `.git`) |
| `RUN/sandbox/home` | `/etc/skel` plus `/usr/share/omarchy/config`: a home as Omarchy leaves it |
| `RUN/sandbox/state` | `XDG_STATE_HOME`, so install state lands in `state/dotfiles/` |
| `RUN/sandbox/bin` | the whole `PATH`: plain tools, and `bin/fake` under the name of each command that would change the machine |
| `RUN/sandbox/fake` | the fake machine's state and `calls.log`, every fake call in order |
| `RUN/evidence` | transcripts and snapshots; survives cleanup |

Ready means `doctor` passes. Nothing needs building. Each run is its own directory, so
several can exist side by side. A run goes stale when the working tree changes: make a
new one.

## Doctor

```sh
$V doctor "$RUN"
```

Read-only, exit 1 on any `FAIL`. It checks that the sandbox exists, that its repo copy
still matches the working tree, that `omarchy`, `pacman`, `sudo`, `systemctl`, `hyprctl`
and the others resolve to the fake, that no real harness (`claude`, `hex`, `agy`,
`opencode`, `firefox`) is reachable, that no sandbox link points into the real repo, and
that the real `~/.local/state/dotfiles` has not changed since `new`. Run it first, and
again at the end: the last line is the proof that the drive stayed in the sandbox.

## Drive

```sh
$V install "$RUN"                          # ./install.sh; the first run adds --profile <the one new chose>
$V install "$RUN" --profile laptop         # any install.sh arguments pass through
$V sh "$RUN" LABEL -- CMD...               # any command, cwd = sandbox repo, sandbox HOME and PATH
$V byhand "$RUN"                           # the README's "By hand" files: nightlight location, ~/.ssh/pve.local, ~/Games/battlenet
$V snapshot "$RUN" LABEL                   # links into the repo, backups, state files, fake calls, fake machine state
```

`install` and `sh` print the transcript and return the command's exit code.

**Paths in the sandbox home go inside `bash -c '…'` with single quotes.** After `--`, a
bare `~` or `$HOME` is expanded by your own shell and names the real home; `sh` refuses
such an argument. Edit a profile with
`$V sh "$RUN" profile -- bash -c 'printf "basics\nghostty\n" > profiles/t'` and inspect
with `$V sh "$RUN" look -- bash -c 'cat ~/.config/ghostty/config'`. Paths relative to the
sandbox repo (`profiles/t`, `./omarchy-diff`) need no wrapper.

Stable handles, all from `install.sh` and `lib/helpers.sh`:

- Output lines: `profile set to`, `linked    <path>`, `unlinked  <path> (restored <bak>)`,
  `backed up <path> -> <path>.bak.<epoch>`, `warning: <path> had been replaced by a real
  file; kept it as <path>.drift.<epoch>`, `-- off: <feature>`, `run: <command>`,
  `added to <file>: <line>`, `removed from <file>: <line>`, `menu: set <id>`,
  `error: <feature>/setup failed (exit N)`.
- State files in `RUN/sandbox/state/dotfiles/`: `profile`, `applied`, `links`
  (`feature<TAB>path`), `packages` (`feature<TAB>package`), `install.log`.
- A no-op run prints nothing and exits 0.

Interactive prompts go through `gum`. The fake prints `RUN/sandbox/fake/gum-answer`, so
write the answer there before the command: one picker row per line for `--pick` (only the
first word of each row is used), or `merge`, `keep mine` or `later` for
`omarchy-diff --merge`. Without that file the fake `gum` fails, as a prompt with no
terminal would.

The fake machine keeps what setup scripts read back: installed packages
(`fake/packages`, empty at the start, so every `packages`/`aur` entry is "missing"),
enabled units (`fake/units`), mise toolchains (`fake/mise`), font, default terminal, bar
settings in the sandbox `shell.json`, the screensaver toggle, the default agent and
installed hooks. Edit those files to stage a machine, e.g. add a line to `fake/packages`
for a package that was "already there". Every other fake call is logged and succeeds.
`sudo` is logged and never executed.

To change what the fake does, edit `.claude/skills/verify/bin/fake`. To let a script use
another plain tool, add it to `plain=` in `verify`; a missing one shows up as
`command not found` in the transcript.

### The live session (read-only)

Features that ship a `hypr.lua` are only proven loaded by the running compositor, and the
linked files are already live. An agent shell has no `HYPRLAND_INSTANCE_SIGNATURE`:

```sh
export HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" | head -1)
hyprctl configerrors                 # empty or "no errors" is a pass
hyprctl binds -j | jq -r '.[] | "\(.modmask) \(.key) \(.dispatcher) \(.arg)"' | grep -i <key>
ls -l ~/.config/hypr/features/       # which feature files the session loads
```

Those three read. `hyprctl reload`, `hyprctl dispatch`, `hyprctl eval` and anything that
moves windows or changes monitors act on the user's desktop: say what will happen and
wait for a go. What only the user can see (a bar widget, a window landing somewhere) is
asked, not reported.

## Evidence

Everything lands in `RUN/evidence/`:

- `NN-<label>.txt` per `install` or `sh`: the command, stdout and stderr, `exit: N`.
- `<label>.snapshot` per `snapshot`: the resulting state.

A proof is a transcript of the action, a snapshot of the state after it, and the final
`doctor`. Standards:

- Go through `./install.sh` with a profile, the way the user does. Sourcing
  `lib/helpers.sh` and calling `run_script` is what `tests/` do; it is not this proof.
- Capture before and after: `snapshot` before the action, `snapshot` after, and `diff`
  the two files. A final listing alone does not show what the action did.
- Check side effects next to the output: a `linked` line and the link in the snapshot, a
  `run: omarchy pkg add` line and the row in `state: packages` and in `fake/packages`.
- Idempotence is part of every claim: run `install` a second time and show the
  transcript with no lines between the command and `exit: 0`.
- The fake stands in only for the machine boundary (Omarchy's commands, pacman, systemd,
  sudo, the network). A proof that needs the real behavior of one of those, say that
  `omarchy bar set` accepts the key, is not covered here. Name it as unverified.
- What the sandbox reads from the real machine without changing it: `/usr/share/omarchy`
  (stock files, the menu, snapshots' upstream) and `/etc` (`cmp` against installed udev
  and systemd drop-ins).

## Cleanup

```sh
$V clean "$RUN"
```

Removes `RUN/sandbox` and lists what stays in `RUN/evidence`. No process outlives a
command, so there is nothing to kill. Run it after a failed drive as well. Old runs under
`~/.cache/dotfiles-verify/` are only evidence directories; leave them for the user.

## Helpers

- `.claude/skills/verify/verify` is the harness. `verify` with no arguments prints its
  usage; every subcommand is shown above.
- `.claude/skills/verify/bin/fake` is the fake machine. It is linked into
  `RUN/sandbox/bin` under each name in `fakes=` and is never called by hand.

## Feature map

`features/README.md` indexes one recipe per user-facing behavior. Read it before
driving, and drive every entry point the recipe lists.
