# dotfiles (Omarchy)

Overrides for an [Omarchy](https://omarchy.org/) system, as opt-in features
that per-machine profiles select. `README.md` has the layout and what a feature
can hold. For *what* to put in a config (Hyprland, bar, themes, hooks,
`omarchy` commands), use the `omarchy` skill.

The pre-commit hook runs `tests/run`: `tests/lint.sh` holds the repo's
mechanical rules, the other files test one feature each.

## Why it's shaped this way

This repo is a diff against Omarchy, not a config. Omarchy owns the defaults
and keeps updating them; every file here should be justifiable as "this line
differs from stock and I know why".

- A feature is one user-visible effect, named by that effect (`lid-hibernate`,
  not `systemd-logind`). Group tiny related tweaks (`hypr-tweaks`, `basics`)
  instead of making a feature per line.
- Profiles are the only machine-specific thing. A new machine is a new profile
  picking from the same features.
- Dropping a feature from a profile must fully undo it, so prefer mechanisms
  that layer over Omarchy's files (a `hypr.lua`, `hooks/*.d/`, a git
  `[include]`, a `source` line, `omarchy bar set`) to a copy that replaces
  Omarchy's file. Keep a file to the lines that change something, without
  Omarchy's commented-out template examples.
- Some things stay manual on purpose: third-party plugins that run unsandboxed,
  tray pins, signing keys. When automating something needs sudo or a script we
  don't control, lean toward the README's "By hand" list instead.

## Working here

- Linked files are live: editing the repo copy edits the real config. Edit the
  repo path, or use `sed -i --follow-symlinks`: plain `sed -i` replaces the
  symlink with a detached copy. After a Hyprland edit, run
  `hyprctl reload && hyprctl configerrors`.
- `setup` and `off` guard every action, so a rerun does nothing and prints
  nothing. Give a new one a `tests/<feature>.sh` that runs it against stubs,
  rerun included.
- `features/nvim/.../lazy-lock.json` is tracked and lazy rewrites it on every
  install or update: commit it with any nvim change, and on its own as
  `chore: bump nvim plugins` after a plain `:Lazy update`.
- Neovim changes update the cheatsheet (`features/nvim/.../lua/cheatsheet/`).
  Every new map gets a `desc`, or it is invisible there. A new key prefix gets
  an entry in `groups.lua`. A new, removed or reworked feature gets its
  `features.lua` entry added, dropped or rewritten.
- `docs/customizations.md` (tracked) and `docs/current-state.html` (gitignored:
  it names LAN addresses and hardware) describe how this machine differs from
  stock Omarchy *now*, not how it got there. When a change alters that
  difference (a feature added or dropped, an override removed, a hand-made file
  or service changed, an attention item resolved), update both in the same
  change. The tracked file names roles ("the NAS"), not addresses or hardware.
- The `quill` branch is the archived pre-Omarchy setup. Don't port its patterns.

## Rules and what enforces them

Corrected on something? Fix it and add its row. A row enforced by "nothing"
that gets corrected again gets a check in the same change. Drop a row once the
mistake can't happen.

| Rule | Enforced by |
|---|---|
| No addresses, coordinates or hardcoded home paths in tracked files | `tests/lint.sh` |
| Feature shape: `about`, no host checks, no raw package managers, stock copies declared in `upstream`, profiled features documented | `tests/lint.sh` |
| A feature's test changes with its `setup` | pre-commit runs `tests/run` |
| Cheatsheet keys exist as maps | `tests/nvim-cheatsheet.sh` |
| No mise Python (it shadows the system `python3`) | `tests/dev-envs.sh` |
| A failing `setup` or `off` command stops the install | `run_script` in `install.sh` |
| State docs current, maps have a `desc`, window titles and other personal data stay out of commits | nothing: this file |
| Wait for a go, no unasked changes or reverts, report only what was observed, simplest approach first, check an off-topic message is in the right chat | nothing: `~/.agents/AGENTS.md` |
