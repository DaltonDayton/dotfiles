#!/usr/bin/env bash
# Behavior of ./omarchy-review against a fake Omarchy tree and a fake repo.
# Everything runs under a temp dir: OMARCHY_PATH, XDG_*_HOME and a stub
# omarchy-version on PATH, so the real system is never read or written.
set -uo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # <name> <command...>: the command's exit status is the verdict
  local name=$1; shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; fail=1; fi
}
has()   { grep -qF -- "$1" <<<"${!2}"; }   # <needle> <name of variable holding the text>
hasnt() { ! has "$@"; }
is()    { [ "$1" = "$2" ]; }

# --- fixtures ---------------------------------------------------------------
om=$tmp/omarchy repo=$tmp/repo cfg=$tmp/cfg marker=$tmp/state/dotfiles/omarchy-changed
export OMARCHY_PATH=$om XDG_CONFIG_HOME=$cfg XDG_STATE_HOME=$tmp/state PATH=$tmp/bin:$PATH
export OMARCHY_REGION_FILE=$tmp/region   # absent: the global region
mkdir -p "$tmp/bin" "$om/default/hypr/bindings/regions" "$om/default/omarchy" "$om/config/omarchy" "$om/migrations" \
         "$repo/upstream" "$repo/features/t" "$cfg/omarchy" "$tmp/state/dotfiles"
printf '#!/bin/bash\ncat %q\n' "$tmp/version" > "$tmp/bin/omarchy-version"; chmod +x "$tmp/bin/omarchy-version"
echo 4.5.0-3 > "$tmp/version"
echo laptop > "$tmp/state/dotfiles/profile"
printf '4.4.0-1\n50\n' > "$repo/upstream/VERSION.desktop"
cp "$src/omarchy-diff" "$src/omarchy-review" "$repo/"
cat > "$repo/upstream/watch" <<'W'
default/hypr/bindings/*.lua
default/hypr/bindings/regions/*.lua
default/hypr/input.lua
default/hypr/looknfeel.lua
default/hypr/windows.lua
config/omarchy/shell.json
default/omarchy/omarchy-menu.jsonc
W
: > "$repo/features/t/upstream"
cat > "$repo/features/t/hypr.lua" <<'L'
o.bind("SUPER + ALT + SHIFT + B", "Mine", "true")
o.bind("SUPER + ALT + O", "Mine too", "true")
o.bind("SUPER + SHIFT + M", "Mine over a region key", "true")
o.bind("SUPER + SHIFT + W", "Mine over another region's key", "true")
o.rebind("SUPER + RETURN", "My terminal", "true")
o.rebind("SUPER + F12", "Mine over a key stock dropped", "true")
hl.config({ input = { touchpad = { natural_scroll = true } } })
hl.config({
  misc = { focus_on_activate = false },
})
L
cat > "$om/default/hypr/bindings/tiling.lua" <<'L'
o.bind("SUPER + SHIFT + ALT + B", "Stock thing", "true")
o.bind("SUPER + RETURN", "Terminal", "true")
L
printf 'o.bind("SUPER + SHIFT + M", "Region music", "true")\n' > "$om/default/hypr/bindings/regions/global.lua"
printf 'o.bind("SUPER + SHIFT + W", "Other region chat", "true")\n' > "$om/default/hypr/bindings/regions/cn.lua"
printf 'hl.config({ input = { touchpad = { natural_scroll = false } } })\n' > "$om/default/hypr/input.lua"
printf 'hl.config({ misc = { focus_on_activate = true } })\n' > "$om/default/hypr/looknfeel.lua"
printf -- '-- windows\n' > "$om/default/hypr/windows.lua"
cat > "$om/default/omarchy/omarchy-menu.jsonc" <<'M'
{
  // Power
  "system.lock": {"icon":"L","label":"Lock","action":"lock"},
  "system.reboot": {"icon":"R","label":"Reboot","alt":"system.firmware","action":"reboot https://example.org/x"},
}
M
mkdir -p "$cfg/omarchy/extensions"
cat > "$cfg/omarchy/extensions/omarchy-menu.jsonc" <<'M'
{
  "system.lock": {"icon":"L","label":"Lock","action":"my-lock"},
  "system.reboot": {"action":"my-reboot"},
  "mine.row": {"label":"Mine","action":"mine"}
}
M
echo '{"bar":{"background":"opaque","layout":{"center":[{"id":"omarchy.clock","format":"dddd HH:mm"}],"right":[{"id":"omarchy.camera"},{"id":"omarchy.tray"}]}},"dock":{"position":"bottom"}}' > "$om/config/omarchy/shell.json"
echo '{"bar":{"background":"none","layout":{"center":[{"id":"omarchy.clock","format":"ddd d MMM HH:mm"}],"right":[{"id":"omarchy.tray","pinned":["a","b"]},{"id":"mine.widget"}]}}}' > "$cfg/omarchy/shell.json"
printf 'echo "First migration"\n' > "$om/migrations/100.sh"
printf 'echo "Second migration"\n' > "$om/migrations/200.sh"

review() { (cd "$repo" && ./omarchy-review "$@" 2>&1); }
vline() { sed -n "${1}p" "$repo/upstream/VERSION.${2:-laptop}"; }

# --- 1. first run records the baselines and the version, nothing is due -----
out=$(review); rc=$?
check "first run exits 0"                 is "$rc" 0
check "VERSION records version"           is "$(vline 1)" 4.5.0-3
check "VERSION records newest migration"  is "$(vline 2)" 200
check "watched baselines recorded"        test -f "$repo/upstream/default/hypr/input.lua" -a -f "$repo/upstream/config/omarchy/shell.json.laptop"
cp "$repo/upstream/config/omarchy/shell.json.laptop" "$repo/upstream/config/omarchy/shell.json.desktop"
check "glob in watch expands"             test -f "$repo/upstream/default/hypr/bindings/tiling.lua"
check "no migrations listed on first run" hasnt "First migration" out
out=$(review --check); rc=$?
check "check: nothing due"                is "$rc" 0
check "check: no marker"                  test ! -e "$marker"

# --- 2. a key I bind that stock also binds, regardless of modifier order ----
out=$(review)
check "collision reported with stock description" has 'Stock thing' out
check "collision names my key"                   has 'SUPER + ALT + SHIFT + B' out
check "collision names my feature"               has 'features/t/hypr.lua' out
check "non-colliding key not reported"           hasnt 'SUPER + ALT + O' out
check "collision with this region's keys"        has 'Region music' out
check "another region's keys ignored"            hasnt 'Other region chat' out
check "rebind over a stock key is not a collision" hasnt 'SUPER + RETURN' out
check "rebind of a key stock dropped is reported" has 'SUPER + F12' out
check "and says stock no longer binds it"        has 'stock no longer binds' out

# --- 3. my bar keys versus stock, flagged only when stock moved -------------
check "differing bar key listed"                 has 'bar.background' out
check "differing bar key shows both values"      has '"none"' out
check "key absent from mine listed"              has 'dock.position' out
check "unchanged stock value not flagged"        hasnt 'stock changed' out
check "stock widget with no settings, missing from mine" has 'bar.layout.right.omarchy.camera  mine (absent)  stock (no settings)' out
check "my widget with no settings, absent from stock" has 'bar.layout.right.mine.widget  mine (no settings)  stock (absent)' out
check "widget in both is not listed as missing"  hasnt 'omarchy.tray  mine' out

# --- 3b. menu rows that override a stock row --------------------------------
menu=$(grep -A3 'menu rows' <<<"$out")
check "partial override of a stock row reported" has 'system.reboot' menu
check "and names the fields it drops"            has 'alt' menu
check "full row with another action not reported" hasnt 'system.lock' menu
check "a row of my own not reported"             hasnt 'mine.row' menu

# --- 4. stock changes a watched file that I pin an option in ---------------
printf 'hl.config({ input = { touchpad = { natural_scroll = true } } })\n' > "$om/default/hypr/input.lua"
out=$(review --check); rc=$?
check "check: watched change is due"             is "$rc" 1
check "check: marker set"                        test -e "$marker"
out=$(review)
pinned=$(grep -i 'pin' <<<"$out")
check "watched diff shown"                       has '== default/hypr/input.lua' out
check "watched diff has the hunk"                has '+hl.config({ input = { touchpad = { natural_scroll = true } } })' out
check "pinned option flagged"                    has 'natural_scroll' pinned
check "unrelated pinned option not flagged"      hasnt 'focus_on_activate' pinned
check "marker cleared after review"              test ! -e "$marker"
out=$(review)
check "baseline advanced: second run quiet"      hasnt '== default/hypr/input.lua' out

# --- 5. version bump: migrations since the marker, release link ------------
echo 4.6.0-1 > "$tmp/version"
printf 'echo "Third migration"\n' > "$om/migrations/300.sh"
jq '.bar.background = "glass"' "$om/config/omarchy/shell.json" > "$tmp/sj" && mv "$tmp/sj" "$om/config/omarchy/shell.json"
out=$(review --check); rc=$?
check "check: version bump is due"               is "$rc" 1
check "check: says the range"                    has '4.5.0-3 -> 4.6.0-1' out
out=$(review)
bgline=$(grep 'bar.background' <<<"$out")
check "review: range"                            has '4.5.0-3 -> 4.6.0-1' out
check "review: releases link"                    has 'github.com/omacom/omarchy/releases' out
check "review: new migration listed"             has 'Third migration' out
check "review: old migrations not listed"        hasnt 'Second migration' out
check "review: bar key flagged when stock moved" has 'stock changed' bgline
check "VERSION advanced"                         is "$(vline 1):$(vline 2)" 4.6.0-1:300
out=$(review --check); rc=$?
check "check: quiet after review"                is "$rc" 0

# --- 6. each profile has its own review marker -----------------------------
check "laptop reviews left desktop's marker alone" is "$(vline 1 desktop):$(vline 2 desktop)" 4.4.0-1:50
echo desktop > "$tmp/state/dotfiles/profile"
out=$(review --check); rc=$?
check "desktop is still due after laptop's review" is "$rc" 1
check "and from its own version"                  has '4.4.0-1 -> 4.6.0-1' out
out=$(review)
check "desktop review advances its marker"        is "$(vline 1 desktop):$(vline 2 desktop)" 4.6.0-1:300
bgline=$(grep 'bar.background' <<<"$out")
check "desktop still sees the shell.json diff"    has '== config/omarchy/shell.json' out
check "and the flag on the moved key"             has 'stock changed since last review' bgline
check "a shared diff laptop reviewed is not shown" hasnt '== default/hypr/input.lua' out
out=$(review)
check "desktop's shell.json baseline advanced"    hasnt '== config/omarchy/shell.json' out

# --- 7. no profile recorded -------------------------------------------------
rm "$tmp/state/dotfiles/profile" "$marker" 2>/dev/null
echo 4.7.0-1 > "$tmp/version"
for cmd in "omarchy-review" "omarchy-review --check" "omarchy-diff"; do
  out=$(cd "$repo" && ./$cmd 2>&1); rc=$?
  check "no profile: $cmd fails"                  is "$rc" 1
  check "no profile: $cmd says only the fix"      is "$out" "no profile recorded: run ./install.sh --profile NAME in $repo"
done
check "no profile: no marker file written"        is "$(cd "$repo/upstream" && echo VERSION*)" "VERSION.desktop VERSION.laptop"
check "no profile: markers unchanged"             is "$(vline 1):$(vline 1 desktop)" 4.6.0-1:4.6.0-1

exit $fail
