---
name: install-safety
description: Exhaustively checks what install.sh leaves behind (it never loses a file, link or package it did not make, dropping a feature undoes it, a rerun is silent) by running the real script from every reachable state in a sandbox. Use before committing any change to install.sh's linking, unlinking, backup, package or state-file code, or to run_script, ensure_line or remove_line in lib/helpers.sh, and when asked whether the installer can lose data or leave a dropped feature behind.
---

# install-safety: what install.sh leaves behind

`tests/install.sh` checks a dozen histories someone thought of. This check runs the real
`install.sh` and `lib/helpers.sh` from **every** state reachable, within the bounds below,
by mixing installer runs with profile edits, a file moving between features, outside
writes to linked paths, and runs that fail part way. It is a search, not a proof: a pass
covers the bounds and the fixture, not every profile.

No verifier runs on bash, and a hand-written model of the script would drift from it, so
the check drives the script itself. Nothing touches the real home or the real repo: each
worker copies `install.sh` and `lib/` into a sandbox under `$TMPDIR` with fake `pacman`,
`omarchy` and `date`.

## Run it

```sh
python3 .claude/skills/install-safety/explore.py            # about 45 s; exit 0 = nothing beyond known findings
python3 .claude/skills/install-safety/explore.py --selftest # about 70 s; every property fails on a broken variant
python3 .claude/skills/install-safety/explore.py --deep     # about 3.5 min: the failed run may come anywhere
```

Needs `python3` and `bash`, nothing else. Run the first on every change to covered code,
`--selftest` when you changed `explore.py` or a line a mutant edits, `--deep` when you
changed how state files, backups or failure handling work. Don't run two at once: they slow each other down.

Each property prints one of:

| Line | Meaning | Exit |
|---|---|---|
| `pass` | held in every explored state | 0 |
| `KNOWN` | fails, and is listed in `known-findings` | 0 |
| `FAIL` | fails and is not listed: your change broke it, or you found a new bug | 1 |
| `FIXED` | listed, and no longer fails: delete its line from `known-findings` | 1 |

Results come in two groups. **steady**: no run on the path was made to fail. **faults**: one
run failed part way (a `setup` or `off` exiting non-zero after its first change, or
`omarchy pkg add` / `omarchy pkg drop` failing). A `FAIL` or `KNOWN` is followed by the
shortest path that reaches it, as numbered steps, and `=>` what was wrong at the end.

## The properties

Checked after every run, clean or failed:

- `keeps-user-files`: content someone else wrote to a linked path is still in the home, in place or as `.bak.*` / `.drift.*`. Harm: a config the user wrote is gone.
- `keeps-foreign-links`: a symlink the user made at a linked path is not destroyed without a copy. Harm: the user's own link silently vanishes.
- `keeps-user-packages`: a package installed before install.sh first ran is never removed. Harm: dropping a feature uninstalls something the user relies on.

Checked after a clean run (nothing injected, exit 0):

- `links-in-place`, `no-stray-links`: the links into the repo are exactly those of enabled features. Harm: a dropped feature keeps overriding a config.
- `setup-effects-match-profile`: a feature's setup effect (a line added with `ensure_line`) is present exactly when the feature is enabled. Harm: a dropped feature's `off` never ran.
- `packages-match-profile`: the packages install.sh added are exactly those enabled features list.
- `backups-restored`: a path no feature links any more has its backup back, not stranded as `.bak.*`.
- `applied-matches-profile`: `~/.local/state/dotfiles/applied` lists the profile's features.
- `rerun-silent`: a second clean run prints nothing and changes nothing.

Checked on every fault-free run:

- `clean-run-succeeds`: it exits 0, unless two enabled features link the same path.
- `conflict-changes-nothing`: that conflict exits non-zero and leaves the home, the packages and install.sh's records as they were.
- `same-result-every-time`: a run that tripped a property is tried three times from the same state; if the tries disagree, this is reported in place of the property.

## Bounds and what is left out

The fixture (`write_features` in `explore.py`): features `x` and `y`; `~/.b` is always
y's; `~/.a` is shipped by x, by y, or by both (the conflict). Each has a `setup`/`off`
pair that adds/removes one line in `~/.rc`. x lists `pkgs` and (in `aur`) `pkgx`; y lists
`pkgs`; `pkgs` may be installed before the first run.

| Bound | Default | `--deep` |
|---|---|---|
| Outside writes of a real file to `~/.a` or `~/.b` per history | 1 | 1 |
| User-made symlinks at `~/.a` per history | 1 | 1 |
| Failed runs per history | 1 | 1 |
| Actions after the failed run | 2 | 2 |
| Failed run may follow an outside write or user symlink | no | yes |

`--writes N` and `--after-fault N` widen a bound by hand, and the cost grows steeply:
`--deep --writes 2 --after-fault 3` took 40 minutes (870,000 states) on 32 threads. It
passed on 2026-12-25 except for the stranded backup listed under fixed findings, which
`--deep` alone also reaches. Progress (states per depth) goes to stderr.

One action is one whole installer run or one edit between runs. Not covered:

- A run killed at an arbitrary line (Ctrl-C, power loss), or two runs at once. Failures happen only at the three injected points.
- Two backups of one path in the same second. The fake clock gives every backup a later second; `.bak.<epoch>` names would collide otherwise.
- `linkdirs`, `hypr.lua` links, the Hyprland loader line and reload, `--pick`, the profile chooser, the `-debug` package rule.
- `ensure_block`, `remove_block`, `bar_set`, `menu_set`, `menu_drop`, `json_edit`.
- Every real feature's `setup` and `off`. The check proves the machinery, not that a given `off` undoes its `setup`.
- Blank lines in `~/.rc` are ignored when comparing states (`ensure_line` adds one each time, `remove_line` leaves it).

## Known findings

Listed in `known-findings`. Do not edit a property or the fixture to make one pass. If
the user asks for a fix, fix the code, watch the check print `FIXED`, then delete the line.

1. **A package whose removal failed is never tried again** (`packages-match-profile`, faults only). The user decided on 2026-12-25 to keep this behaviour; it is a known limitation, not work to do.
   When `omarchy pkg drop` fails, `drop_packages` warns and keeps the package recorded under the dropped feature, but only features in `applied` are ever looked at again, and the feature has just left it.
   Path: profile lists x; `./install.sh`; profile edited to drop x; `./install.sh` while `omarchy pkg drop` fails (it warns); `./install.sh` again says nothing and x's packages stay installed.
   Why it stays: retrying on every run would ask for sudo and warn on every run for as long as something else depends on the package, and the kept record still lets a later re-enable and drop remove it.

Fixed on 2026-12-25, with the check printing `FIXED` for each; kept here so a regression is recognised:

- A user's own symlink at a linked path was replaced with no copy. `link()` now moves aside anything that exists and is not a link into `$REPO/features/`.
- A feature dropped after a failed run was never undone, because `applied` and `links` were written only at the end of a run. `mark_applied`, `unmark_applied` and `own_link` now record progress as the run goes.
- A backup was stranded as `.bak.*` when a path was being handed from a dropped feature to an enabled one, the run failed before the relink, and that feature was then dropped too (`backups-restored`, found by `--deep`). `unlink_and_restore` now leaves such a link in place for the new feature to replace.
- `printf … | grep -q` under `pipefail` sometimes read a listed feature as not listed (the writer dies of SIGPIPE, status 141, when grep exits first; about 1 lookup in 1500 under heavy load), which ran an enabled feature's `off`. `in_list` and `lists_path` replaced all four uses in `install.sh`. Feature scripts use `| has_line` (`lib/helpers.sh`) for the same reason, and `tests/lint.sh` rejects a pipe into `grep -q` in `install.sh`, `lib/helpers.sh` and every `setup`/`off`.

## Reading a FAIL

1. Reproduce the printed path by hand before believing it. Build `x`/`y` as in `write_features`, or adapt the first lines of `tests/install.sh`, which already runs `install.sh` in a throwaway home.
2. It is a **real bug** when the steps are things a user or program can do and the end state breaks the property as worded above. Report the path in those words. Do not change the property.
3. It is a **modelling error** when the fixture or a fake differs from the real thing (a fake `omarchy` behaving unlike the real one, a property stricter than what install.sh promises in its header comment). Fix `explore.py`, say so in your report, and rerun `--selftest`. One was fixed this way already: a refused conflict run still records the chosen profile name, which `conflict-changes-nothing` now allows.
4. `same-result-every-time` means the tries disagreed: something in the run depends on timing. The usual cause is a pipe into `grep -q` under `pipefail` (see the fixed findings). It may not show on the next run; it is still real.

## When a change is intended

- New output wording, log format, argument parsing: no update needed; the check reads files, not messages (except that a silent rerun must print nothing).
- A new state file under `~/.local/state/dotfiles/`: add its name in `snapshot()`.
- A new promise (say, undoing `linkdirs`): extend the fixture in `write_features`, add the property to `PROPS` and to `always()` or `after_clean_run()`, and add a mutant to `MUTANTS` that breaks the guarding line. A property with no mutant that it catches is not done.
- `--selftest` prints `STALE` when a line a mutant edits has changed: update that mutant's `old` string to the new line. `MISSED` means the property can no longer fail on that break: find out why before going on.
- A behaviour change that makes a property wrong: change the property's check and its sentence here in the same commit, and say in the commit message which promise changed.

## Coverage record

Last confirmed to describe the code at commit **`9ebfbbe`**.

| File | Covered | Checked by |
|---|---|---|
| `install.sh` | `in_list`, `lists_path`, `targets`, the conflict check (`dupes`), `was_linked`, `is_linked`, `link`, `mark_applied`, `unmark_applied`, `own_link`, `unlink_and_restore`, `unlink_feature`, `needed_by`, `drop_packages`, step 3 (dropped features), step 4 (packages, links, `setup`), the stale-link sweep, the writes of `applied`, `links`, `packages` | all properties |
| `lib/helpers.sh` | `run_script`, `ensure_line`, `remove_line` | `setup-effects-match-profile`, `clean-run-succeeds`, the faults group |

To see whether covered code changed since the sync commit:

```sh
git log --oneline 9ebfbbe..HEAD -- install.sh lib/helpers.sh
git diff 9ebfbbe -- install.sh lib/helpers.sh
```

If either prints anything, read the diff against the table and the fixture, update
`explore.py` where the code's behaviour moved, run the check and `--selftest`, and only
then replace the commit above (and in the two commands) with the commit you confirmed.
Never move it forward just because the check passes. For a larger catch-up, use
`/maintain-formal-verification-skill`.
