# Pick features

`./install.sh --pick` shows every feature with its `about` line, the profile's current
ones preselected, rewrites `profiles/<name>` from what is ticked, and applies the result.
`--profile <name>` switches this machine to another profile and remembers it.

## Sub-features

- `pick-rewrite` the profile file becomes the ticked feature names, one per line.
- `pick-apply` newly ticked features are applied and unticked ones undone in the same run.
- `pick-cancel` cancelling the picker changes nothing and exits non-zero.
- `profile-switch` `--profile` is remembered in `state/dotfiles/profile`; later runs need no argument.
- `profile-unknown` a profile that does not exist stops before any change.

## How to get to it (user POV)

- `./install.sh --pick`
- `./install.sh --profile <name>` and `./install.sh --profile=<name>`

## Driving it with verify

Preconditions:

- A new run; `$V doctor "$RUN"` passes; `$V byhand "$RUN"` has run.
- Profile `t` lists `basics` and `bar-tweaks` and is applied.

- **Pick.** `printf 'basics   anything\nfont   anything\n' > "$RUN/sandbox/fake/gum-answer"`, then `$V install "$RUN" --pick`. Exit `0`; `profiles/t now lists: basics font`, `-- off: bar-tweaks` with two `run: omarchy bar set` lines, then `run: omarchy pkg add ttf-cascadia-mono-nerd` and `run: omarchy font set CaskaydiaMono Nerd Font`.
- **Profile file.** `$V sh "$RUN" pick-file -- cat profiles/t`. Exactly `basics` and `font`.
- **What the picker was offered.** `grep '^gum' "$RUN/sandbox/fake/calls.log" | tail -1`. One row per directory in `features/`, and `--selected=` naming the rows for `basics` and `bar-tweaks`.
- **Cancel.** `rm "$RUN/sandbox/fake/gum-answer"`, `$V install "$RUN" --pick`. `error: cancelled`, exit `1`, and `profiles/t` unchanged.
- **Switch, both spellings.** `$V sh "$RUN" p2 -- bash -c 'echo basics > profiles/u'`, `$V install "$RUN" --profile u`, then `$V install "$RUN" --profile=t`. `profile set to u`, then `profile set to t`; `$V sh "$RUN" pick-state -- bash -c 'cat "$XDG_STATE_HOME/dotfiles/profile"'` prints `t`.
- **Unknown.** `$V install "$RUN" --profile nope`. `error: no profile 'nope' in profiles/`, exit `1`, and a snapshot taken before and after is identical.

## Gotchas

- The fake `gum` returns the answer file whatever it was asked, so it cannot prove the preselection is rendered. The `--selected=` argument in `calls.log` is the observable part; how the checklist looks is for the user to confirm.
- `--pick` drops the comment header from the profile file. That is current behavior.
- `--pick` rewrites `profiles/<name>` in the sandbox repo only. `doctor` allows that difference.
