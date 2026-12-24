#!/usr/bin/env bash
# install.sh end to end in a throwaway HOME and repo, with two features that
# only link files: first run, rerun, a link replaced by a real file, and each
# feature dropped again. Epochs in backup names are masked.
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/repo/features/x/files/.cfg" "$T/repo/features/y/files" "$T/repo/profiles" "$T/home"
cp "$repo/install.sh" "$T/repo/"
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

exit "$fail"
