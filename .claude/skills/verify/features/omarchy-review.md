# Keep up with Omarchy

`./omarchy-diff` shows what Omarchy changed in the stock files this repo snapshots and can
merge those changes in. `./omarchy-review` lists everything due for a look after an
Omarchy update and records the reviewed version; `--check` is the quiet form the
post-update hook runs, which also raises a marker the shell nags about.

## Sub-features

- `diff-show` a unified diff per snapshot whose stock file moved; nothing when in sync.
- `diff-merge` `--merge` asks per file (merge, keep mine, later); `--merge --all` merges without asking; the baseline advances.
- `diff-baseline` a snapshot with no baseline gets one recorded.
- `review-full` version range and migrations, snapshots, watched stock files, binding and option overlaps, `shell.json` differences, then `reviewed: Omarchy <version>`.
- `review-check` silent exit 0 when nothing is due; reasons plus `run ./omarchy-review in <repo>` and exit 1 when something is.
- `review-marker` `state/dotfiles/omarchy-changed` exists exactly while something is due.
- `review-hook` the `basics` feature installs `post-update.d/omarchy-review.hook`.

## How to get to it (user POV)

- `./omarchy-diff`, `./omarchy-diff --merge`, `./omarchy-diff --merge --all`
- `./omarchy-review`, `./omarchy-review --check`
- `omarchy update`, which runs the hook.

## Driving it with verify

Preconditions:

- A new run; `$V doctor "$RUN"` passes.
- Profile `t` lists `basics`, `bar-tweaks`, `nightlight-sunset` and is applied.
- Run the steps in order: each staging step builds on the state the one before left.

- **In sync.** `$V sh "$RUN" diff-clean -- ./omarchy-diff` prints nothing, exit `0`. `$V sh "$RUN" check-clean -- ./omarchy-review --check` prints nothing, exit `0`.
- **Full review.** `$V sh "$RUN" review -- ./omarchy-review`. Exit `0`; `== shell.json keys that differ from stock` lists `bar.layout.center.omarchy.clock.format  mine "ddd d MMM HH:mm"  stock "dddd HH:mm"` and the `showPercentage` row; last line `reviewed: Omarchy <version>`.
- **Stock moved.** `$V sh "$RUN" stale -- bash -c 'echo "# older stock line" >> upstream/config/hypr/hyprsunset.conf'`. Then `$V sh "$RUN" diff-show -- ./omarchy-diff` prints `== config/hypr/hyprsunset.conf` and a diff removing that line. `$V sh "$RUN" check-due -- ./omarchy-review --check` prints `snapshot configs changed` and `run ./omarchy-review in …`, exit `1`.
- **Marker.** `$V sh "$RUN" marker -- bash -c 'ls "$XDG_STATE_HOME/dotfiles/omarchy-changed"'`. Exit `0` after the step above.
- **Merge, asked.** `echo "keep mine" > "$RUN/sandbox/fake/gum-answer"`, `$V sh "$RUN" merge-keep -- ./omarchy-diff --merge`. `kept mine, baseline advanced`; a following `./omarchy-diff` prints nothing and the marker is gone.
- **Merge, all.** `$V sh "$RUN" stale2 -- bash -c 'echo "# older stock line" >> upstream/config/starship.toml'`, then `$V sh "$RUN" merge-all -- ./omarchy-diff --merge --all`. `== config/starship.toml`, `merged    features/basics/files/.config/starship.toml`; afterwards `./omarchy-diff` prints nothing and `cmp upstream/config/starship.toml /usr/share/omarchy/config/starship.toml` exits `0`.
- **Merge, conflict.** Stage the stale line in `upstream/config/hypr/hyprsunset.conf` again and run `--merge --all`. `CONFLICT  features/nightlight-sunset/files/.config/hypr/hyprsunset.conf  (resolve the <<<<<<< markers)` and the same for `nightlight-fixed`: both copies changed the lines next to the staged one.
- **Version bump.** `echo 0.0.1 > "$RUN/sandbox/fake/omarchy-version"`, `$V sh "$RUN" check-version -- ./omarchy-review --check`. `Omarchy <reviewed> -> 0.0.1`, exit `1`.
- **Hook.** `$V sh "$RUN" hook -- bash -c 'cat ~/.config/omarchy/hooks/post-update.d/omarchy-review.hook'`. It calls `RUN/sandbox/repo/omarchy-review --check` and `notify-send` on failure. Run it: `$V sh "$RUN" hook-run -- bash -c '~/.config/omarchy/hooks/post-update.d/omarchy-review.hook'`; exit `0`, and `notify-send Omarchy\ review\ due …` appears in `fake/calls.log` only when something is due.

## Gotchas

- Stock files are read from the real `/usr/share/omarchy`, so "stock moved" is staged by editing the sandbox baseline under `upstream/`, never the stock file.
- If the real Omarchy is ahead of `upstream/VERSION` in the working tree, the "in sync" steps report a version bump. That is a true finding about the repo, not a harness fault.
- `./omarchy-review` rewrites `upstream/VERSION` in the sandbox repo. `doctor` allows differences under `upstream/`.
- The release-notes line is a URL; nothing is fetched.
- `omarchy update` itself is not driven. The hook is run by hand.
