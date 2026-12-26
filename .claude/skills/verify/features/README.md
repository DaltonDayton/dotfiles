# dotfiles verification map

This directory is the maintained source for verifying what a user of this repo can do
with it. Read the index, then use the matching file as the recipe. Commands assume the
repo root as the working directory and `V=.claude/skills/verify/verify`.

## Baseline preconditions

- `tests/run` prints nothing and exits 0.
- `RUN=$($V new)` made a run for this drive, and `$V doctor "$RUN"` shows no `FAIL`.
- The sandbox home is stock: no profile applied, `fake/packages` empty, no by-hand files.
- Never point a recipe at the real home or run the real `./install.sh`.

## Driving conventions

- Start every recipe from a new run unless its preconditions say otherwise.
- Treat every command as literal. Profile `t` is a scratch profile written inside the
  sandbox repo; `desktop` and `laptop` are the real ones.
- Match on the output handles listed in `SKILL.md`, not on line counts. Epochs in
  `.bak.<epoch>` names differ per run.
- Take a `snapshot` before and after a mutation and `diff` the two.
- End with `$V doctor "$RUN"`, then `$V clean "$RUN"`.

## Proof and skip reporting

- CLI proof is the transcript file: command, output, `exit: N`.
- Mutation proof adds a snapshot diff showing the link, state row or fake-machine value.
- Record the feature ID and entry point with every artifact name (`sh` and `snapshot`
  take a label).
- Report an unreachable path with the command tried and the unmet precondition.
- A journey that fails stays failed. Its reason goes under `Gotchas`. Do not swap in an
  easier profile and call the same sub-feature verified.

## Feature entry contract

Each file has an H1, one paragraph on the user-visible behavior, then four H2 sections in
this order: `Sub-features`, `How to get to it (user POV)`, `Driving it with verify`,
`Gotchas`.

## Features

- [Apply a profile](./apply-profile.md): first install, links, backups, packages, setup scripts, silent rerun.
- [Drop a feature](./drop-feature.md): `off`, unlink and restore, package removal, renamed features.
- [Pick features](./pick-features.md): `--pick` rewrites the profile and applies it, `--profile` switches.
- [Drift and failure safety](./drift-and-failures.md): a link replaced by a real file, a failing setup, conflicting features, a bad profile.
- [Keep up with Omarchy](./omarchy-review.md): `omarchy-diff`, `omarchy-review`, `--check` and the reminder marker.
- [Hyprland features, live](./hyprland-live.md): a feature's `hypr.lua` loaded by the running session, read-only.
