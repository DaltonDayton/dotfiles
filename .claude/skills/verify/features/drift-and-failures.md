# Drift and failure safety

The installer never deletes what it did not make. A linked file that something rewrote in
place is kept as `.drift.<epoch>` and relinked; a setup that fails stops the run with the
feature's name; two features that link the same path, or a profile naming a missing
feature, stop before anything changes.

## Sub-features

- `drift-keep` a real file where a link used to be is kept as `<path>.drift.<epoch>`, with the `diff` command to compare.
- `fail-setup` a failing command in `setup` ends the run: `error: <feature>/setup failed (exit N)`, exit 1.
- `fail-conflict` two enabled features linking one path: `error: conflicting features:` naming both and the path.
- `fail-typo` a profile line with no `features/<name>`: error before any change.
- `foreign-link` a link at one of our paths that points elsewhere is left alone on drop.

## How to get to it (user POV)

- Run a tool that rewrites a linked file (`sed -i` without `--follow-symlinks`, `omarchy font set` on a linked config), then `./install.sh`.
- Enable both night-light features, or mistype a feature name in a profile, then `./install.sh`.

## Driving it with verify

Preconditions:

- A new run; `$V doctor "$RUN"` passes; `$V byhand "$RUN"` has run.
- Profile `t` lists `basics` and `nightlight-sunset` and is applied; a rerun prints nothing.

- **Drift.** `$V sh "$RUN" drift -- bash -c 'sed -i s/^#.*// ~/.config/starship.toml'`, then `$V install "$RUN"`. `warning: …/starship.toml had been replaced by a real file; kept it as …/starship.toml.drift.<epoch>`, the `compare: diff …` line, `linked    …/starship.toml`. `$V snapshot "$RUN" drift-after` lists the `.drift.` file and the link again; the feature's copy in `RUN/sandbox/repo` is unchanged.
- **Conflict.** `$V sh "$RUN" conflict -- bash -c 'echo nightlight-fixed >> profiles/t'`, `$V install "$RUN"`. `error: conflicting features:` with `nightlight-fixed and nightlight-sunset both link …/hyprsunset.conf`, exit `1`. A snapshot before and after is identical.
- **Typo.** `$V sh "$RUN" typo -- bash -c 'printf "basics\nnightlight-sunset\nnope\n" > profiles/t'`, `$V install "$RUN"`. `error: profiles/t lists 'nope', but features/nope doesn't exist`, exit `1`, snapshots identical.
- **Failing setup.** `$V sh "$RUN" failing -- bash -c 'mkdir features/zz && echo scratch > features/zz/about && printf "say one\nfalse\nsay two\n" > features/zz/setup && printf "basics\nnightlight-sunset\nzz\n" > profiles/t'`, `$V install "$RUN"`. `one`, then `error: zz/setup failed (exit 1)`, exit `1`, no `two`.
- **Foreign link.** `$V sh "$RUN" foreign -- bash -c 'ln -sfn /dev/null ~/.local/bin/nightlight-auto'`, drop `nightlight-sunset` from `t`, `$V install "$RUN"`. No `unlinked` line for that path, and it still points at `/dev/null`.

## Gotchas

- After a failed setup, `state: applied` and `state: links` are not rewritten, so the next run treats the features before the failure as already linked and repeats nothing for them. Judge by the snapshot, not by the absence of output.
- `sed -i --follow-symlinks` edits the repo copy and causes no drift. Use plain `sed -i` to stage drift.
- A scratch feature (`zz`) makes `doctor` report the sandbox repo as stale. That one `FAIL` is expected in the runs that create it; the other doctor lines still count.
