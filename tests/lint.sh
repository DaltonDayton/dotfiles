#!/usr/bin/env bash
# Repo rules that hold for every feature, checked instead of written down in
# CLAUDE.md. Each failure names the fix. Run against another tree with
# REPO=<dir>; OMARCHY_PATH overrides where stock Omarchy lives.
set -uo pipefail
repo=${REPO:-$(cd "$(dirname "$0")/.." && pwd)}
omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
cd "$repo" || exit 1
fail=0
bad() { echo "FAIL $*"; fail=1; }

for d in features/*/; do
  f=$(basename "$d")
  [[ -s $d/about && $(wc -l < "$d/about") -le 1 ]] ||
    bad "$f: needs a one-line features/$f/about (the picker shows it)"

  # A feature is the same on every machine; what differs goes in a profile.
  while IFS= read -r hit; do
    bad "$hit: host check inside a feature. Split it into a feature each profile can pick"
  done < <(find "$d" \( -name setup -o -name off -o -path '*/setup.d/*' -o -path '*/off.d/*' -o -name hypr.lua \) -type f \
    -exec grep -HnE 'hostname|HOSTNAME|uname +-n' {} + | cut -d: -f1,2)

  # A copy of a stock config file replaces Omarchy's, so it has to be tracked
  # as a snapshot, and has to differ from stock to be worth shipping.
  [[ -d $d/files/.config && -d $omarchy/config ]] || continue
  while IFS= read -r p; do
    [[ -f $omarchy/config/$p ]] || continue
    if cmp -s "$omarchy/config/$p" "$d/files/.config/$p"; then
      bad "$f: files/.config/$p is identical to Omarchy's default. Delete it"
    elif ! grep -qF -- ".config/$p"$'\t' "$d/upstream" 2>/dev/null; then
      bad "$f: files/.config/$p replaces Omarchy's copy. Add '.config/$p<TAB>config/$p' to features/$f/upstream, then ./omarchy-diff"
    fi
  done < <(cd "$d/files/.config" && find . -type f -printf '%P\n')
done

while IFS= read -r hit; do
  bad "$hit: raw package manager. Use omarchy pkg add / omarchy pkg aur add / omarchy pkg drop, or the feature's packages/aur file"
done < <({ find features \( -name setup -o -name off -o -path '*/setup.d/*' -o -path '*/off.d/*' -o -path '*/files/.local/bin/*' \) -type f -print; echo install.sh; } |
  xargs -d '\n' grep -HnE '\b(pacman +-[SRU]|yay|paru)\b' | cut -d: -f1,2)

for f in $(cat profiles/* | grep -v '^[[:space:]]*#' | awk NF | sort -u); do
  [[ -d features/$f ]] || { bad "profiles list '$f', but features/$f doesn't exist"; continue; }
  grep -qwF -- "$f" docs/customizations.md ||
    bad "$f: in a profile but not in docs/customizations.md. Add its line there (and in docs/current-state.html)"
done

while IFS= read -r hit; do
  bad "$hit: an IP address in a tracked doc. Name the role instead (\"the NAS\")"
done < <(grep -HnE '\b[0-9]{1,3}(\.[0-9]{1,3}){3}\b' README.md CLAUDE.md docs/customizations.md | cut -d: -f1,2)

(( fail )) || echo "ok   lint"
exit "$fail"
