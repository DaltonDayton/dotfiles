#!/usr/bin/env bash
# Behavior of features/firefox-session/files/.local/bin/firefox-session that needs
# no compositor: `plan` (snapshot + window list -> placements) and `backup`, against
# fixture JSON and a throwaway HOME. exit and restore drive Hyprland and Firefox, so
# they are checked by an actual reboot.
set -uo pipefail
script=$(cd "$(dirname "$0")/.." && pwd)/features/firefox-session/files/.local/bin/firefox-session
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # <name> <command...>
  local name=$1; shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; fail=1; fi
}
is() { [ "$1" = "$2" ]; }

win() { # <address> <class> <title>
  jq -cn --arg a "$1" --arg c "$2" --arg t "$3" '{address:$a,class:$c,title:$t,workspace:{name:"1"},at:[0,0],size:[100,100]}'
}
clients() { jq -cs . > "$tmp/clients.json"; }
plan() { "$script" plan "$tmp/snapshot.json" "$tmp/clients.json" "$@"; }
placed() { plan "${@:2}" | jq -c --arg a "$1" '.[] | select(.address == $a) | [.workspace, .x, .width]'; }

cat > "$tmp/snapshot.json" <<'EOF'
{
  "firefox": [
    {"title": "Home / X", "workspace": "1", "x": 12, "width": 576},
    {"title": "Some Video - YouTube", "workspace": "1", "x": 602, "width": 2826},
    {"title": "dotfiles", "workspace": "11", "x": 1727, "width": 1667}
  ],
  "terminal": {"class": "com.mitchellh.ghostty", "workspace": "11", "x": 46, "width": 1667}
}
EOF

echo "== plan"
{ win 0xa firefox "Home / X — Mozilla Firefox"
  win 0xb firefox "(3) Some Video - YouTube — Mozilla Firefox"
  win 0xc firefox "dotfiles — Mozilla Firefox"
  win 0xd firefox "Something new — Mozilla Firefox"
  win 0xe com.mitchellh.ghostty "desktop: dotfiles"; } | clients
check "exact title is placed"            is "$(placed 0xa)" '["1",12,576]'
check "unread prefix is ignored"         is "$(placed 0xb)" '["1",602,2826]'
check "third window goes to its monitor" is "$(placed 0xc)" '["11",1727,1667]'
check "window not in snapshot is left"   is "$(placed 0xd)" ''
check "terminal is left without address" is "$(placed 0xe)" ''
check "terminal is placed by address"    is "$(placed 0xe 0xe)" '["11",46,1667]'
check "plan is ordered left to right"    is "$(plan 0xe | jq -c 'map(.address)')" '["0xa","0xb","0xe","0xc"]'

{ win 0xa firefox "Home / X — Mozilla Firefox"; win 0xb firefox "(1) Home / X — Mozilla Firefox"; } | clients
check "two windows with one title are left" is "$(plan | jq -c .)" '[]'

jq '.firefox += [{"title": "Home / X", "workspace": "2", "x": 0, "width": 500}]' "$tmp/snapshot.json" > "$tmp/dup.json"
win 0xa firefox "Home / X — Mozilla Firefox" | clients
check "title saved twice is left" is "$("$script" plan "$tmp/dup.json" "$tmp/clients.json" | jq -c .)" '[]'
check "no snapshot gives an empty plan" is "$("$script" plan "$tmp/missing.json" "$tmp/clients.json" | jq -c .)" '[]'

echo "== backup"
export HOME=$tmp/home XDG_STATE_HOME=$tmp/home/.local/state
profile=$HOME/.config/mozilla/firefox/abc.default-release
dest=$XDG_STATE_HOME/firefox-session/backups
mkdir -p "$profile/sessionstore-backups"
count() { find "$dest" -type f 2>/dev/null | wc -l; }
echo one > "$profile/sessionstore-backups/recovery.jsonlz4"
"$script" backup
check "first run copies the session" is "$(count)" 1
check "copy matches the source" cmp -s "$profile/sessionstore-backups/recovery.jsonlz4" "$dest"/*
"$script" backup
check "unchanged session is not copied again" is "$(count)" 1
echo two > "$profile/sessionstore-backups/recovery.jsonlz4"
"$script" backup
check "changed session is copied" is "$(count)" 2

# Closed Firefox: recovery.jsonlz4 is gone and the session is sessionstore.jsonlz4.
rm "$profile/sessionstore-backups/recovery.jsonlz4"
echo three > "$profile/sessionstore.jsonlz4"
"$script" backup
check "closed-browser session file is used" is "$(count)" 3

for i in 1 2 3; do echo "old$i" > "$dest/session-old$i.jsonlz4"; touch -d "5 days ago" "$dest/session-old$i.jsonlz4"; done
echo four > "$profile/sessionstore.jsonlz4"
"$script" backup
check "copies past 3 days are pruned" is "$(find "$dest" -name 'session-old*' | wc -l)" 0
check "recent copies survive pruning" is "$(count)" 4

# A long-idle machine must not prune itself down to nothing.
find "$dest" -type f -exec touch -d "9 days ago" {} +
"$script" backup
check "the newest 3 are kept however old" is "$(count)" 3

rm -rf "$HOME/.config/mozilla"
check "no profile fails loudly" bash -c '! "$0" backup 2>/dev/null' "$script"

exit $fail
