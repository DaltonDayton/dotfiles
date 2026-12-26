#!/usr/bin/env bash
# menu_set and menu_drop (lib/helpers.sh) against the shapes the menu file takes:
# Omarchy's commented template on a new machine, a file with rows and comment
# lines, plain JSON, and one jq cannot make sense of.
set -uo pipefail
source "$(dirname "$0")/../lib/test.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T
say() { echo "$*"; }
die() { echo "die: $*"; exit 1; }
source "$repo/lib/helpers.sh"
mkdir -p "${MENU_JSON%/*}"
row='{"label":"Mine","action":"true"}'

printf '{\n  // Extend the menu with JSONC.\n  // "personal": {"label":"Personal"},\n}\n' > "$MENU_JSON"
check "a row goes into Omarchy's commented template" "$(menu_set a.b "$row")" "menu: set a.b"
check "which is then plain JSON holding the row" "$(jq -c . "$MENU_JSON")" '{"a.b":{"label":"Mine","action":"true"}}'
check "setting it again changes nothing" "$(menu_set a.b "$row")" ""

printf '{\n  // mine\n  "x.y": {"label":"Kept"}\n}\n' > "$MENU_JSON"
menu_set a.b "$row" > /dev/null
check "rows next to comment lines are kept" "$(jq -c . "$MENU_JSON")" '{"x.y":{"label":"Kept"},"a.b":{"label":"Mine","action":"true"}}'
check "a row is dropped" "$(menu_drop a.b; jq -c . "$MENU_JSON")" 'menu: dropped a.b
{"x.y":{"label":"Kept"}}'

printf '{\n  // mine\n  "a.b": {"label":"Old"}\n}\n' > "$MENU_JSON"
check "a row is dropped from a file with comment lines" "$(menu_drop a.b; jq -c . "$MENU_JSON")" 'menu: dropped a.b
{}'

echo '{ "x.y": nonsense }' > "$MENU_JSON"
check "a file that is not JSON stops the install, untouched" "$( (menu_set a.b "$row") 2>&1; cat "$MENU_JSON")" \
"die: $MENU_JSON is not plain JSON
{ \"x.y\": nonsense }"
exit "$fail"
