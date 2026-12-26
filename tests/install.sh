#!/usr/bin/env bash
# install.sh end to end in a throwaway HOME and repo: linking, a rerun, a link
# replaced by a real file, features dropped and renamed, a setup that fails
# (and its feature dropped afterwards), and someone else's symlink in the way.
# Epochs in backup names are masked.
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/repo/features/x/files/.cfg" "$T/repo/features/y/files" "$T/repo/profiles" "$T/home"
cp -r "$repo/install.sh" "$repo/lib" "$T/repo/"
echo a > "$T/repo/features/x/files/.cfg/a"; echo b > "$T/repo/features/x/files/.b"; echo y > "$T/repo/features/y/files/.y"
echo mine > "$T/home/.b"   # a real file in the way of x's link
fail=0
check() { # <name> <got> <want>
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fail=1; fi
}
install() { # [args]: output with the temp dir as T
  HOME=$T/home XDG_STATE_HOME=$T/state HYPRLAND_INSTANCE_SIGNATURE='' bash "$T/repo/install.sh" "$@" 2>&1 |
    sed -E "s|$T|T|g; s/[0-9]{10}/EPOCH/g"
}

printf 'x\ny\n' > "$T/repo/profiles/t"
check "first run links, backing up the file in the way" "$(install --profile t)" \
'profile set to t
backed up T/home/.b -> T/home/.b.bak.EPOCH
linked    T/home/.b
linked    T/home/.cfg/a
linked    T/home/.y'
check "rerun is silent" "$(install)" ""

rm "$T/home/.cfg/a"; echo drifted > "$T/home/.cfg/a"
check "a link replaced by a real file is kept as drift and relinked" "$(install)" \
'warning: T/home/.cfg/a had been replaced by a real file; kept it as T/home/.cfg/a.drift.EPOCH
         compare: diff T/repo/features/x/files/.cfg/a T/home/.cfg/a.drift.EPOCH
linked    T/home/.cfg/a'

echo x > "$T/repo/profiles/t"
check "a dropped feature is unlinked" "$(install)" \
'-- off: y
unlinked  T/home/.y'
echo '# none' > "$T/repo/profiles/t"
check "dropping a feature restores the file its link replaced" "$(install)" \
'-- off: x
unlinked  T/home/.b (restored T/home/.b.bak.EPOCH)
unlinked  T/home/.cfg/a'
check "the restored file has its content back" "$(cat "$T/home/.b")" "mine"

mkdir -p "$T/repo/features/old/files" "$T/repo/features/s"
echo o > "$T/repo/features/old/files/.o"; echo "was here" > "$T/home/.o"
echo old > "$T/repo/profiles/t"; install > /dev/null
mv "$T/repo/features/old" "$T/repo/features/new"; echo new > "$T/repo/profiles/t"
check "a renamed feature relinks without restoring the backup into its way" "$(install)" \
'-- off: old
linked    T/home/.o'
echo '# none' > "$T/repo/profiles/t"
check "the backup comes back when the renamed feature is dropped" "$(install | tail -1); $(cat "$T/home/.o")" \
  "unlinked  T/home/.o (restored T/home/.o.bak.EPOCH); was here"

mkdir -p "$T/repo/features/p" "$T/repo/features/q"
echo 'say "p: changed"' > "$T/repo/features/p/setup"; echo 'say "q: changed"' > "$T/repo/features/q/setup"
printf 'p\nq\n' > "$T/repo/profiles/t"
log=$T/state/dotfiles/install.log; before=$(grep -c '^== ' "$log")
install > /dev/null
check "one run writes one log header, however many setups report" "$(( $(grep -c '^== ' "$log") - before ))" "1"
check "the run leaves no marker behind" "$(find "$T/state/dotfiles" -name '.header.*' | wc -l)" "0"
echo '# none' > "$T/repo/profiles/t"; install > /dev/null

printf 'say "s: one"\nfalse\nsay "s: two"\n' > "$T/repo/features/s/setup"
echo s > "$T/repo/profiles/t"
check "a failing setup command stops the install" "$(install; echo "rc=${PIPESTATUS[0]}")" \
's: one
error: s/setup failed (exit 1)
rc=1'
printf '[[ a == b ]] && say never\n' > "$T/repo/features/s/setup"
check "a setup ending on a false test is not a failure" "$(install; echo "rc=${PIPESTATUS[0]}")" "rc=0"

mkdir -p "$T/repo/features/u/files"; echo u > "$T/repo/features/u/files/.u"; echo "was here" > "$T/home/.u"
echo false > "$T/repo/features/u/setup"; echo u > "$T/repo/profiles/t"; install > /dev/null
echo '# none' > "$T/repo/profiles/t"
check "a feature dropped after its setup failed is still undone" "$(install | grep -v ' s$'); $(cat "$T/home/.u")" \
'-- off: u
unlinked  T/home/.u (restored T/home/.u.bak.EPOCH); was here'

mkdir -p "$T/repo/features/v/files"; echo v > "$T/repo/features/v/files/.v"
echo theirs > "$T/theirs"; ln -s "$T/theirs" "$T/home/.v"
echo v > "$T/repo/profiles/t"
check "a symlink someone else made is moved aside, not replaced" "$(install)" \
'backed up T/home/.v -> T/home/.v.bak.EPOCH
linked    T/home/.v'
echo '# none' > "$T/repo/profiles/t"; install > /dev/null
check "and it comes back when the feature is dropped" "$(readlink "$T/home/.v" | sed "s|$T|T|")" "T/theirs"

exit "$fail"
