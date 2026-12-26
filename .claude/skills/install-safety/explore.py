#!/usr/bin/env python3
"""Bounded exhaustive check of install.sh's promises about what it leaves behind.

Runs the real install.sh and lib/helpers.sh (copied into a sandbox, never the
live repo or home) from every state reachable by interleaving installer runs
with profile edits, files moving between features, outside writes to linked
paths, and injected failures. States are deduplicated, so the search ends when
no action leads anywhere new. Breadth first, so a reported path is a shortest
one. SKILL.md next to this file says what each property means and how to read
a failure.
"""
import argparse
import multiprocessing as mp
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
BASH = shutil.which("bash")
TOOLS = ("bash dirname mkdir touch rm cat find sort grep awk cut sed readlink mv ln mktemp comm "
         "tail head basename tr wc cp").split()
AT = "@ROOT@"                 # stands for the sandbox root inside a stored state
BASE = 1000000000             # the fake clock starts here: 10 digits, like a real epoch

# The fixture: two features and two linked paths. ~/.a is shipped by x, by y,
# or by both (a conflict), which is the "layout". ~/.b is always y's.
FEATURES = ("x", "y")
PKGS = {"x": ("pkgs", "pkgx"), "y": ("pkgs",)}   # pkgs is shared; x lists pkgx in `aur`
PATHS = (".a", ".b")
LAYOUTS = ("x", "y", "both")
FAULTS = ("setup-x", "setup-y", "off-x", "off-y", "pkg", "pkgdrop")

PROPS = {
    "keeps-user-files": "content someone else wrote to a linked path is still in the home (in place, or as .bak/.drift)",
    "keeps-foreign-links": "a symlink the user made at a linked path is not destroyed without a copy",
    "keeps-user-packages": "a package that was installed before install.sh first ran is never removed",
    "clean-run-succeeds": "a run with nothing failing exits 0, unless two enabled features link the same path",
    "conflict-changes-nothing": "a run refused for conflicting features exits non-zero and leaves the home, the packages and its own records as they were",
    "links-in-place": "after a clean run, every path an enabled feature ships is a link to it",
    "no-stray-links": "after a clean run, no link into the repo remains except those of enabled features",
    "setup-effects-match-profile": "after a clean run, a feature's setup effect is present exactly when it is enabled",
    "packages-match-profile": "after a clean run, the packages install.sh added are exactly those enabled features list",
    "backups-restored": "after a clean run, a path no feature links any more has its backup back, not left as .bak",
    "rerun-silent": "a second clean run right after a clean run prints nothing and changes nothing",
    "applied-matches-profile": "after a clean run, the `applied` state file lists exactly the profile's features",
    "same-result-every-time": "the same run from the same state gives the same result each time it is tried",
}

ROOT = None  # this process's sandbox


def targets(layout, enabled):
    """{dst: feature} for every path the enabled features ship under this layout."""
    out = {}
    for f in enabled:
        ships = [".b"] if f == "y" else []
        if layout in (f, "both"):
            ships.append(".a")
        for p in ships:
            out.setdefault(p, []).append(f)
    return out


def src(f, p):
    return f"{AT}/repo/features/{f}/files/{p}"


# ---------------------------------------------------------------- sandbox

def make_root(base, srcdir):
    global ROOT
    ROOT = Path(tempfile.mkdtemp(prefix="w", dir=base))
    for d in ("bin", "repo/profiles", "home", "state", "pac", "tmp"):
        (ROOT / d).mkdir(parents=True)
    for t in TOOLS:
        os.symlink(shutil.which(t), ROOT / "bin" / t)
    stub("pacman", '[[ ${1:-} == -Q && -e $PAC/${2:-} ]]')
    stub("omarchy", '''case "${1:-} ${2:-}" in
  "pkg add") [[ $FAULT == pkg ]] && exit 1; shift 2; for p; do : > "$PAC/$p"; done ;;
  "pkg aur") [[ $FAULT == pkg ]] && exit 1; shift 3; for p; do : > "$PAC/$p"; done ;;
  "pkg drop") [[ $FAULT == pkgdrop ]] && exit 1; shift 2; for p; do rm -f "$PAC/$p"; done ;;
esac''')
    # Each backup gets a later second than the one before it.
    stub("date", '''case "${1:-}" in
  +%s) n=$(<"$CLOCK"); echo $((n + 1)) > "$CLOCK"; echo "$n" ;;
  *) echo "2000-01-01 00:00:00" ;;
esac''')
    shutil.copy(Path(srcdir) / "install.sh", ROOT / "repo/install.sh")
    shutil.copytree(Path(srcdir) / "lib", ROOT / "repo/lib")
    (ROOT / "elsewhere").write_text("the user's own file\n")


def stub(name, body):
    p = ROOT / "bin" / name
    p.write_text(f"#!{BASH}\n{body}\n")
    p.chmod(0o755)


def write_features(layout):
    feats = ROOT / "repo/features"
    shutil.rmtree(feats, ignore_errors=True)
    for f in FEATURES:
        d = feats / f
        d.mkdir(parents=True)
        (d / "about").write_text(f"fixture {f}\n")
        # A setup effect made with the real helpers, then the injected failure.
        (d / "setup").write_text(
            f'ensure_line "$HOME/.rc" "{f}-on"\nif [[ ${{FAULT:-}} == setup-{f} ]]; then exit 1; fi\n')
        (d / "off").write_text(
            f'remove_line "$HOME/.rc" "{f}-on"\nif [[ ${{FAULT:-}} == off-{f} ]]; then exit 1; fi\n')
        if f == "x":
            (d / "packages").write_text("pkgs\n")
            (d / "aur").write_text("pkgx\n")
        else:
            (d / "packages").write_text("pkgs\n")
        for p in targets(layout, [f]):
            (d / "files").mkdir(exist_ok=True)
            (d / "files" / p).write_text(f"repo {f} {p}\n")


def materialize(s):
    for d in ("home", "state", "pac", "tmp"):
        shutil.rmtree(ROOT / d, ignore_errors=True)
        (ROOT / d).mkdir()
    stamps = set()
    for path, kind, data in s["home"]:
        p = ROOT / "home" / path
        p.parent.mkdir(parents=True, exist_ok=True)
        if kind == "l":
            os.symlink(data.replace(AT, str(ROOT)), p)
        else:
            p.write_text(data)
        m = re.search(r"\.(?:bak|drift)\.(\d+)$", path)
        if m:
            stamps.add(m.group(1))
    if s["st"]:
        (ROOT / "state/dotfiles").mkdir()
    for name, content in s["st"]:
        (ROOT / "state/dotfiles" / name).write_text(content.replace(AT, str(ROOT)))
    for p in s["pac"]:
        (ROOT / "pac" / p).touch()
    (ROOT / "clock").write_text(str(BASE + len(stamps)))
    write_features(s["layout"])
    (ROOT / "repo/profiles/t").write_text("".join(f + "\n" for f in s["profile"]))


def snapshot(s):
    """The sandbox as a state. Backup stamps are renumbered by age, and blank
    lines in ~/.rc dropped, so that states differing only in those are one."""
    home = []
    hroot = ROOT / "home"
    for dirpath, dirs, files in os.walk(hroot):
        for n in list(dirs) + files:
            p = Path(dirpath) / n
            rel = str(p.relative_to(hroot))
            if p.is_symlink():
                home.append([rel, "l", os.readlink(p).replace(str(ROOT), AT)])
            elif p.is_file():
                text = p.read_text()
                if rel == ".rc":
                    text = "".join(l + "\n" for l in text.split("\n") if l)
                home.append([rel, "f", text])
    stamp = re.compile(r"^(.*\.(?:bak|drift)\.)(\d+)$")
    order = sorted({stamp.match(e[0]).group(2) for e in home if stamp.match(e[0])})
    for e in home:
        m = stamp.match(e[0])
        if m:
            e[0] = m.group(1) + str(BASE + order.index(m.group(2)))
    st = []
    for name in ("applied", "links", "packages", "profile"):
        p = ROOT / "state/dotfiles" / name
        if p.exists():
            st.append((name, p.read_text().replace(str(ROOT), AT)))
    return dict(s, home=tuple(sorted(tuple(e) for e in home)), st=tuple(st),
                pac=tuple(sorted(os.listdir(ROOT / "pac"))))


def key(s):
    return tuple(sorted(s.items()))


def install(fault):
    env = {"HOME": str(ROOT / "home"), "XDG_STATE_HOME": str(ROOT / "state"), "PATH": str(ROOT / "bin"),
           "HYPRLAND_INSTANCE_SIGNATURE": "", "FAULT": fault or "", "PAC": str(ROOT / "pac"),
           "CLOCK": str(ROOT / "clock"), "TMPDIR": str(ROOT / "tmp"), "LC_ALL": "C"}
    r = subprocess.run([BASH, str(ROOT / "repo/install.sh"), "--profile", "t"], env=env, text=True,
                       stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    return r.returncode, r.stdout.replace(str(ROOT), "SANDBOX")


# ---------------------------------------------------------------- the model's actions

def reachable(s, fault):
    """Can a run from this state get to the injected failure? If not, it is the clean run again."""
    applied = dict(s["st"]).get("applied", "").split()
    dropped = [f for f in applied if f not in s["profile"]]
    kind, _, f = fault.partition("-")
    if kind == "setup":
        return f in s["profile"]
    if kind == "off":
        return f in dropped
    if kind == "pkg":
        return any(p not in s["pac"] for g in s["profile"] for p in PKGS[g])
    return bool(dropped) and bool(dict(s["st"]).get("packages"))


def actions(s, after_fault, writes, settled=(), anywhere=False):
    """What can happen next. A history holds at most one failed run, and at
    most `after_fault` further actions once it has happened. Unless `anywhere`,
    the failed run comes before any outside write or user symlink."""
    if s["after"] is not None and s["after"] >= after_fault:
        return []
    home = {p: (k, d) for p, k, d in s["home"]}
    acts = [] if key(s) in settled else [("install", None)]   # settled: a clean run is known to change nothing
    if s["after"] is None and after_fault and (anywhere or not (s["writes"] or s["foreign"])):
        acts += [("install", f) for f in FAULTS if reachable(s, f)]
    for n in range(4):
        prof = tuple(f for i, f in enumerate(FEATURES) if n >> i & 1)
        if prof != s["profile"]:
            acts.append(("profile", prof))
    acts += [("layout", l) for l in LAYOUTS if l != s["layout"]]
    for p in PATHS:
        ours = p in home and home[p][0] == "l" and home[p][1].startswith(AT + "/repo/")
        if s["writes"] < writes and (p not in home or ours):
            acts.append(("write", p))
        if p == ".a" and not s["foreign"] and (p not in home or ours):
            acts.append(("foreign", p))
    return acts


def say(a):
    kind, arg = a
    if kind == "install":
        why = {None: "", "pkg": " while `omarchy pkg add` fails", "pkgdrop": " while `omarchy pkg drop` fails"}
        for f in FEATURES:
            why[f"setup-{f}"] = f" while features/{f}/setup fails after its first change"
            why[f"off-{f}"] = f" while features/{f}/off fails after its first change"
        return "run ./install.sh" + why[arg]
    if kind == "profile":
        return "edit the profile to list: " + (" ".join(arg) or "nothing")
    if kind == "layout":
        return "the repo now ships ~/.a from " + ("both x and y" if arg == "both" else f"feature {arg} only")
    if kind == "write":
        return f"something writes a real file at ~/{arg} (replacing the link, if one was there)"
    return f"the user makes ~/{arg} a symlink to a file of their own"


def always(s):
    """Properties of every state, whatever just happened."""
    bad = []
    files = {d for _, k, d in s["home"] if k == "f"}
    for i in range(1, s["writes"] + 1):
        if f"user {i}\n" not in files:
            bad.append(("keeps-user-files", f"the content of outside write #{i} is nowhere in the home"))
    if s["foreign"] and not any(k == "l" and d == AT + "/elsewhere" for _, k, d in s["home"]):
        bad.append(("keeps-foreign-links", "the user's own symlink is gone and no copy of it was kept"))
    for p in s["pre"]:
        if p not in s["pac"]:
            bad.append(("keeps-user-packages", f"{p} was installed before the first run and is now removed"))
    return bad


def after_clean_run(s):
    """Properties of the state a fault-free, exit-0 run leaves."""
    bad = []
    home = {p: (k, d) for p, k, d in s["home"]}
    want = {p: src(fs[0], p) for p, fs in targets(s["layout"], s["profile"]).items()}
    for p, t in want.items():
        if home.get(p) != ("l", t):
            bad.append(("links-in-place", f"~/{p} should link to {t} and is {home.get(p)}"))
    for p, (k, d) in home.items():
        if k == "l" and d.startswith(AT + "/repo/") and want.get(p) != d:
            bad.append(("no-stray-links", f"~/{p} still links to {d}"))
    rc = home.get(".rc", ("f", ""))[1].split()
    for f in FEATURES:
        if (f"{f}-on" in rc) != (f in s["profile"]):
            bad.append(("setup-effects-match-profile",
                        f"~/.rc {'has' if f'{f}-on' in rc else 'lacks'} {f}-on, and {f} is "
                        f"{'enabled' if f in s['profile'] else 'not enabled'}"))
    need = {p for f in s["profile"] for p in PKGS[f]}
    have = set(s["pac"])
    if need - have:
        bad.append(("packages-match-profile", f"enabled features list {sorted(need - have)}, not installed"))
    if have - need - set(s["pre"]):
        bad.append(("packages-match-profile",
                    f"{sorted(have - need - set(s['pre']))} installed by install.sh, no enabled feature lists it"))
    for p in PATHS:
        left = sorted(q for q in home if q.startswith(p + ".bak."))
        if p not in want and p not in home and left:
            bad.append(("backups-restored", f"~/{p} is free and its backup is still {left}"))
    applied = dict(s["st"]).get("applied", "").split()
    if tuple(applied) != s["profile"]:
        bad.append(("applied-matches-profile", f"applied lists {applied}, the profile lists {list(s['profile'])}"))
    return bad


def step(args):
    """Apply one action to one state in this process's sandbox."""
    s, a = args
    kind, arg = a
    bad = []
    if s["after"] is not None:
        s = dict(s, after=s["after"] + 1)
    if kind == "profile":
        return dict(s, profile=arg), a, bad, False
    if kind == "layout":
        return dict(s, layout=arg), a, bad, False
    if kind in ("write", "foreign"):
        home = [e for e in s["home"] if e[0] != arg]
        if kind == "write":
            n = s["writes"] + 1
            home.append((arg, "f", f"user {n}\n"))
            return dict(s, home=tuple(sorted(home)), writes=n), a, bad, False
        home.append((arg, "l", AT + "/elsewhere"))
        return dict(s, home=tuple(sorted(home)), foreign=True), a, bad, False

    # A violation is retried: install.sh has a timing-dependent path (see
    # SKILL.md, known findings), and a result that comes and goes is reported
    # as that, not as the property it happened to trip.
    before = {prop for prop, _ in always(s)}   # already broken on the way here, and reported there
    tries = [attempt(s, arg, before)]
    if tries[0][1]:
        tries += [attempt(s, arg, before), attempt(s, arg, before)]
    t, bad, said, settled = min(tries, key=lambda r: len(r[1]))
    differ = [r for r in tries if (key(r[0]), r[2]) != (key(t), said)]
    if differ:
        o = differ[0]
        bad = [b for b in bad if all(b[0] in {x[0] for x in r[1]} for r in tries)]
        left = sorted(set(o[0]["home"]) ^ set(t["home"]))
        bad.append(("same-result-every-time", f"one try printed:\n{said}\nanother printed:\n{o[2]}"
                    + (f"\nand the two homes differ in: {left}" if left else "")))
    return t, a, bad, settled


def records(s):
    return [(n, c) for n, c in s["st"] if n != "profile" and c]


def attempt(s, fault, before):
    """One installer run from s: (state after, new violations, what it printed, settled)."""
    materialize(s)
    rc, out = install(fault)
    t = snapshot(s)
    if fault:
        t["after"] = 0
    bad = [b for b in always(t) if b[0] not in before]
    said = f"exit {rc}\n{out}"
    settled = False
    if fault is None:
        conflict = len(targets(s["layout"], s["profile"]).get(".a", [])) > 1
        if conflict:
            if rc == 0 or (t["home"], t["pac"], records(t)) != (s["home"], s["pac"], records(s)):
                bad.append(("conflict-changes-nothing", f"exit {rc}; output:\n{out}"))
        elif rc != 0:
            bad.append(("clean-run-succeeds", f"exit {rc}; output:\n{out}"))
        else:
            bad += after_clean_run(t)
            rc2, out2 = install(None)
            said += f"-- second run: exit {rc2}\n{out2}"
            settled = rc2 == 0 and not out2 and key(snapshot(t)) == key(t)
            if not settled:
                bad.append(("rerun-silent", f"second run: exit {rc2}; output:\n{out2}"))
    return t, bad, said, settled


# ---------------------------------------------------------------- the search

def explore(pool, after_fault, writes, stop_on=None, quiet=False, anywhere=False):
    """Returns ({(phase, property): (path, detail)}, {phase: states}, transitions).
    A finding is "steady" when no run on its path was made to fail, else "faults"."""
    blank = dict(profile=(), layout="x", home=(), st=(), pac=(), pre=(), writes=0, foreign=False, after=None)
    starts = [blank, dict(blank, pac=("pkgs",), pre=("pkgs",))]
    parent = {key(s): None for s in starts}
    frontier, found, transitions, depth, settled = starts, {}, 0, 0, set()
    while frontier:
        depth += 1
        tasks = [(s, a) for s in frontier for a in actions(s, after_fault, writes, settled, anywhere)]
        transitions += len(tasks)
        nxt = []
        for (s, _), (t, a, bad, fix) in zip(tasks, pool.imap(step, tasks, chunksize=8)):
            phase = "steady" if t["after"] is None else "faults"
            for prop, detail in bad:
                if (phase, prop) not in found:
                    found[phase, prop] = (trace(parent, key(s)) + [a], detail)
            if fix:
                settled.add(key(t))
            if key(t) not in parent:
                parent[key(t)] = (key(s), a)
                nxt.append(t)
        if not quiet:
            print(f"  depth {depth}: {len(parent)} states", file=sys.stderr, flush=True)
        if stop_on and stop_on & {p for _, p in found}:
            break
        frontier = nxt
    count = {"steady": sum(1 for k in parent if dict(k)["after"] is None)}
    count["faults"] = len(parent) - count["steady"]
    return found, count, transitions


def trace(parent, k):
    path = []
    while parent[k]:
        k, a = parent[k]
        path.append(a)
    path.reverse()
    start = "packages: pkgs already installed" if dict(k)["pre"] else "packages: none installed"
    return [("start", start)] + path


def show(prop, path, detail):
    print(f"    {PROPS[prop]}")
    for i, a in enumerate(path):
        print(f"      {i}. " + (f"start: empty home, empty profile, {a[1]}" if a[0] == "start" else say(a)))
    print("      => " + detail.rstrip().replace("\n", "\n         "))


MUTANTS = [  # (name, file, old, new, properties of which at least one must fail)
    ("backup deleted instead of moved aside", "install.sh",
     'mv -- "$dst" "$dst.bak.$ts"', 'rm -f -- "$dst"', {"keeps-user-files"}),
    ("unlink without the readlink ownership check", "install.sh",
     '[[ -L $dst && $(readlink -- "$dst") == "$REPO/features/$f/"* ]] || continue',
     '[[ -e $dst || -L $dst ]] || continue', {"keeps-user-files"}),
    ("already-installed packages recorded as ours", "install.sh",
     '[[ -n $p ]] && ! pacman -Q "$p" &>/dev/null && want+=("$p")', '[[ -n $p ]] && want+=("$p")',
     {"keeps-user-packages"}),
    ("link() creates nothing", "install.sh", 'ln -sfn -- "$src" "$dst"', ':', {"links-in-place"}),
    ("link() fails", "install.sh", 'mkdir -p "$(dirname "$dst")"', 'false', {"clean-run-succeeds"}),
    ("conflict check removed", "install.sh",
     '[[ -z $dupes ]] || die "conflicting features:"$\'\\n\'"$dupes"', ':', {"conflict-changes-nothing"}),
    ("links a feature stopped shipping are kept", "install.sh",
     'unlink_and_restore < <(sort "$STATE/links" | comm -23 - <(sort "$NEW_LINKS"))', ':', {"no-stray-links"}),
    ("dropped feature's off not run", "install.sh", '  run_script "$f" off 1', '  :',
     {"setup-effects-match-profile"}),
    ("remove_line removes nothing", "lib/helpers.sh",
     'cat "$tmp" > "$1" && rm "$tmp"                    # cat, not mv', 'rm "$tmp"   #',
     {"setup-effects-match-profile"}),
    ("shared package kept for another feature but no longer recorded", "install.sh",
     'printf \'%s\\t%s\\n\' "$owner" "$p" >> "$tmp"', ':', {"packages-match-profile"}),
    ("dropped feature keeps its packages", "install.sh", '  drop_packages "$f"', '  :',
     {"packages-match-profile"}),
    ("backup not restored on unlink", "install.sh",
     'if [[ -n $bak ]]; then mv -- "$bak" "$dst"; say "unlinked  $dst (restored $bak)"; else',
     'if false; then :; else', {"backups-restored"}),
    ("links remade on every run", "install.sh", 'if ! is_linked "$src" "$dst"; then', 'if true; then',
     {"rerun-silent"}),
    ("applied list not written", "install.sh",
     'printf \'%s\\n\' "${WANT[@]}" | awk NF > "$STATE/applied"', ':', {"applied-matches-profile"}),
]


def selftest(base, jobs, writes):
    """Each property must fail on a variant of the code with its guard broken."""
    ok = True
    for name, file, old, new, props in MUTANTS:
        text = (REPO / file).read_text()
        if text.count(old) != 1:
            print(f"  STALE  {name}: the line this mutant edits occurs {text.count(old)} times in {file}; "
                  f"update MUTANTS in explore.py")
            ok = False
            continue
        srcdir = Path(tempfile.mkdtemp(prefix="mut", dir=base))
        shutil.copy(REPO / "install.sh", srcdir)
        shutil.copytree(REPO / "lib", srcdir / "lib")
        (srcdir / file).write_text(text.replace(old, new))
        with mp.Pool(jobs, make_root, (base, srcdir)) as pool:
            found, _, _ = explore(pool, 0, writes, stop_on=props, quiet=True)
        hit = props & {p for _, p in found}
        print(f"  {'caught' if hit else 'MISSED'}  {name} -> {', '.join(sorted(hit or props))}")
        ok = ok and bool(hit)
    return ok


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--src", default=str(REPO), help="directory holding install.sh and lib/ (default: this repo)")
    ap.add_argument("--after-fault", type=int, default=2, metavar="N",
                    help="a history may hold one failed run and N actions after it; 0 = no run is made to fail")
    ap.add_argument("--writes", type=int, default=1, help="how many outside writes to linked paths a history may hold")
    ap.add_argument("--deep", action="store_true",
                    help="the failed run may also come after an outside write or a user symlink (minutes)")
    ap.add_argument("--jobs", type=int, default=os.cpu_count())
    ap.add_argument("--selftest", action="store_true", help="check that every property fails on a broken variant")
    args = ap.parse_args()
    if args.deep:
        args.writes = max(args.writes, 1)   # raise --writes or --after-fault by hand for more; cost grows steeply

    known, sometimes = set(), set()
    for line in (HERE / "known-findings").read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            known.add(tuple(line.split()[:2]))
            if line.split()[2:] == ["sometimes"] or (line.split()[2:] == ["deep"] and not args.deep):
                sometimes.add(tuple(line.split()[:2]))

    base = tempfile.mkdtemp(prefix="install-safety.")
    try:
        if args.selftest:
            print("selftest: each property against a variant of the code with its guard broken")
            return 0 if selftest(base, args.jobs, args.writes) else 1
        status = 0
        t0 = time.time()
        with mp.Pool(args.jobs, make_root, (base, args.src)) as pool:
            found, count, transitions = explore(pool, args.after_fault, args.writes, anywhere=args.deep)
        print(f"\n{sum(count.values())} states, {transitions} transitions, {time.time() - t0:.0f}s "
              f"(bounds: {args.writes} outside write(s), one failed run and {args.after_fault} action(s) after it"
              f"{'' if args.deep else ', the failed run before any outside write'})")
        for phase in ("steady", "faults") if args.after_fault else ("steady",):
            what = "no run on the path was made to fail" if phase == "steady" else "some run on the path failed part way"
            print(f"\n{phase} ({what}): {count[phase]} states")
            for prop in PROPS:
                hit, expected = (phase, prop) in found, (phase, prop) in known
                if hit and expected:
                    print(f"  KNOWN  {prop}")
                elif hit:
                    print(f"  FAIL   {prop}")
                    status = 1
                elif expected and (phase, prop) not in sometimes:
                    print(f"  FIXED  {prop}: no longer fails; delete its line from known-findings")
                    status = 1
                else:
                    print(f"  pass   {prop}" + ("  (a known finding that these bounds or this run did not reach)" if expected else ""))
                if hit:
                    show(prop, *found[phase, prop])
        print("\nOK: nothing beyond known-findings" if status == 0 else "\nNOT OK: see FAIL / FIXED above")
        return status
    finally:
        shutil.rmtree(base, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
