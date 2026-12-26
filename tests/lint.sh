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
code_lines() { grep -vE '^[^:]+:[0-9]+:[[:space:]]*(#|--)' | cut -d: -f1,2; }   # grep -Hn hits, minus whole-line comments

for d in features/*/; do
  f=$(basename "$d")
  [[ -s $d/about && $(wc -l < "$d/about") -le 1 ]] ||
    bad "$f: needs a one-line features/$f/about (the picker shows it)"

  # A feature is the same on every machine; what differs goes in a profile.
  while IFS= read -r hit; do
    bad "$hit: host check inside a feature. Split it into a feature each profile can pick"
  done < <(find "$d" \( -name setup -o -name off -o -name hypr.lua \) -type f \
    -exec grep -HnE 'hostname|HOSTNAME|uname +-n' {} + | code_lines)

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
done < <({ find features \( -name setup -o -name off -o -path '*/files/.local/bin/*' \) -type f -print; echo install.sh; echo lib/helpers.sh; } |
  xargs -d '\n' grep -HnE '\bpacman +(-[^ ]+ +)*-[A-Z]*[SRU]|\b(yay|paru)\b' | code_lines)

# Feature scripts and the installer run under pipefail.
while IFS= read -r hit; do
  bad "$hit: a pipe into grep -q reads as no match when grep exits before the writer is done. Use '| has_line' (lib/helpers.sh), or in_list in install.sh"
done < <({ find features \( -name setup -o -name off \) -type f -print; echo install.sh; echo lib/helpers.sh; } |
  xargs -d '\n' grep -HnE '\|[^|]*\bgrep +-[a-zA-Z]*q' | code_lines)

for f in $(cat profiles/* | grep -v '^[[:space:]]*#' | awk NF | sort -u); do
  [[ -d features/$f ]] || { bad "profiles list '$f', but features/$f doesn't exist"; continue; }
  grep -qF -- "**$f**" docs/customizations.md ||
    bad "$f: in a profile but has no **$f** entry in docs/customizations.md. Add it there (and in docs/current-state.html)"
done

# The repo is public. What names this network, this place or this user's home
# belongs in an untracked per-machine file that a tracked one reads. These read
# the index, not the working tree, so they judge what a commit would publish.
private() { # <perl regex> <message> [pathspec to skip...]
  local re=$1 msg=$2 hits rc hit; shift 2
  hits=$(git grep --cached -nIiP -e "$re" -- . ':!upstream' ':!*lazy-lock.json' ':!tests/lint.sh' "$@"); rc=$?
  (( rc <= 1 )) || { bad "lint could not search the index (git grep exit $rc)"; return; }
  while IFS= read -r hit; do [[ -z $hit ]] || bad "$(cut -d: -f1,2 <<<"$hit"): $msg"; done <<<"$hits"
}
octet='[0-9]{1,3}'
private "(?<![0-9.])(10\\.$octet|192\\.168|172\\.(1[6-9]|2[0-9]|3[01])|100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7]))\\.$octet\\.$octet(?![0-9]|\\.[0-9])|fd7a:115c:a1e0:" \
  'a LAN or Tailscale address. Read it from an untracked file (as ssh-pve does with ~/.ssh/pve.local) and name the role in docs ("the NAS")'
private '\b(lat|latitude|lon|lng|longitude)\b[^a-z0-9\n]*-?[0-9]{1,3}\.[0-9]{2,}|(?<![0-9.])-?[0-9]{1,3}\.[0-9]{4,}[, ]+-?[0-9]{1,3}\.[0-9]{4,}(?![0-9])' \
  'coordinates. Read them from an untracked file (as nightlight-sunset does with ~/.config/nightlight/location); tests use Greenwich' ':!tests' ':!*/test_*'
private '/home/[a-z][a-z0-9_-]*\b' \
  'a hardcoded home directory, which breaks on another machine or user. Use $HOME or ~ (runbooks in .md and .desktop entries are exempt)' ':!*.md' ':!*.desktop'

(( fail )) || echo "ok   lint"
exit "$fail"
