# dotfiles (Omarchy)

Overrides for an [Omarchy](https://omarchy.org/) system, as opt-in features
that per-machine profiles select. `README.md` has the layout and what a feature
can hold. For *what* to put in a config (Hyprland, bar, themes, hooks,
`omarchy` commands), use the `omarchy` skill.

The pre-commit hook runs `tests/run`: `tests/lint.sh` holds the repo's
mechanical rules (its messages name the fix), `tests/install.sh` runs the
installer end to end, and the other files test one feature each.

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
  nothing, and `off` puts back what `setup` found. Give a new one a
  `tests/<feature>.sh` that runs the whole script through `feature_script`
  (`lib/test.sh`) against stubs, rerun included. To change a JSON file another
  program owns, use `json_edit` (`lib/helpers.sh`).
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

## Rules nothing enforces

Corrected on something? Fix it, and turn it into a check in `tests/` if one can
catch it. If none can, add it here. A rule here that gets corrected again gets
a check in the same change.

- State docs stay current (see above), and every Neovim map has a `desc`.
- Window titles and other personal data stay out of commits. The lint only
  knows addresses, coordinates and home paths.
- How to work with the user is in `~/.agents/AGENTS.md`.
