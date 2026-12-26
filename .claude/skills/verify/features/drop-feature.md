# Drop a feature

Removing a feature's line from the profile undoes it on the next `./install.sh`: its
`off` runs, its links are removed and the files they replaced come back, and the packages
the installer added for it are removed unless another enabled feature lists them.

## Sub-features

- `drop-off` the feature's `off` runs under a `-- off: <feature>` line.
- `drop-unlink` only links that still point into the feature are removed.
- `drop-restore` the newest `.bak.<epoch>` returns to the path.
- `drop-packages` packages the installer added are dropped with `omarchy pkg drop`; ones that were already installed stay.
- `drop-handover` a package another enabled feature lists is kept and re-recorded under that feature.
- `drop-rename` a renamed feature relinks without restoring the backup into its own way.

## How to get to it (user POV)

- Delete the feature's line from `profiles/<name>`, then `./install.sh`.
- Untick it in `./install.sh --pick` (see `pick-features.md`).
- Switch to a profile that does not list it: `./install.sh --profile <other>`.

## Driving it with verify

Preconditions:

- A new run; `$V doctor "$RUN"` passes; `$V byhand "$RUN"` has run.
- Profile `t` lists `basics`, `bar-tweaks`, `ghostty`, `nvim`, `nightlight-sunset` and is applied: `$V sh "$RUN" profile -- bash -c 'printf "basics\nbar-tweaks\nghostty\nnvim\nnightlight-sunset\n" > profiles/t'`, `$V install "$RUN" --profile t`, then `$V install "$RUN"` printing nothing.

- **Before.** `$V snapshot "$RUN" drop-before`.
- **Drop by editing.** `$V sh "$RUN" drop-edit -- bash -c 'printf "basics\nbar-tweaks\n" > profiles/t'`, then `$V install "$RUN"`. Exit `0`. Under `-- off: ghostty`: `removed from …/ghostty/config: config-file = …`, `run: omarchy default terminal foot`, `run: omarchy pkg drop ghostty`. Under `-- off: nightlight-sunset`: three `unlinked` lines, `hyprsunset.conf` with `(restored ….bak.<epoch>)`. Under `-- off: nvim`: `run: mv …/nvim.bak.<epoch> …/nvim`, `unlinked  …/.config/nvim (restored …)`, `run: omarchy pkg drop mermaid-cli`.
- **State.** `$V snapshot "$RUN" drop-after`, then `diff "$RUN"/evidence/drop-{before,after}.snapshot`. The three features leave `state: applied`; their rows leave `state: links` and `state: packages`; `packages:` loses `ghostty` and `mermaid-cli` and keeps `git-delta playerctl`; `terminal:` reads `foot`.
- **Restored content.** `$V sh "$RUN" drop-restored -- bash -c 'cmp ~/.config/hypr/hyprsunset.conf /usr/share/omarchy/config/hypr/hyprsunset.conf'`. Exit `0`.
- **Rerun.** `$V install "$RUN"` prints nothing.
- **Already-installed package stays.** New run: `echo ghostty >> "$RUN/sandbox/fake/packages"` before the first install, apply `t`, drop `ghostty`. No `omarchy pkg drop ghostty` line, and `ghostty` is still in `packages:`.
- **Handover.** New run with profile `t` listing `unreal` and a scratch feature that also lists `openbox`: `$V sh "$RUN" scratch -- bash -c 'mkdir features/zz && echo scratch > features/zz/about && echo openbox > features/zz/packages && printf "unreal\nzz\n" > profiles/t'`, install, drop `unreal`. `kept openbox (still needed by zz)` and a `zz<TAB>openbox` row in `state: packages`.
- **Profile switch entry.** With `t` applied, `$V install "$RUN" --profile laptop`. `-- off:` lines for every feature of `t` that `laptop` lacks.
- **Rename.** `$V sh "$RUN" rename -- bash -c 'mv features/ghostty features/ghostty2 && sed -i s/^ghostty$/ghostty2/ profiles/t'`, install. `-- off: ghostty` followed by the new feature's lines, no `restored` for a path the new feature links.

## Gotchas

- `off` scripts guarded by `command -v claude` or `hex` do nothing in the sandbox.
- `bar-tweaks/off` sets the stock values back through `omarchy bar set`; the fake writes them into the sandbox `shell.json`, so the key stays present with stock's value instead of disappearing.
- Empty directories and `.drift.*` files are left behind by design.
