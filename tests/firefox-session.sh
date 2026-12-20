#!/usr/bin/env bash
# Behavior of features/firefox-session/files/.local/bin/firefox-session that needs
# no compositor: `plan` (snapshot + window list + tabs -> placements), `compose`, `tabs`, `repair`, `backup` and
# `autosnapshot` (hyprctl stubbed), against
# fixture JSON and a throwaway HOME. exit and restore drive Hyprland and Firefox, so
# they are checked by an actual reboot; only exit's hand-off to `omarchy system`
# is checked here, with no Firefox window open.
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

echo "== plan by tabs"
# The session lists each window as its active tab's title plus every tab's URL.
session() { jq -cs . > "$tmp/tabs.json"; }
tabwin() { # <active title> <url...>
  jq -cn --arg t "$1" '{title: $t, urls: $ARGS.positional}' --args "${@:2}"
}
tplaced() { "$script" plan "$tmp/tabsnap.json" "$tmp/clients.json" "" "$tmp/tabs.json" | jq -c --arg a "$1" '.[] | select(.address == $a) | [.workspace, .x, .width]'; }
cat > "$tmp/tabsnap.json" <<'EOF'
{
  "firefox": [
    {"title": "Home / X", "urls": ["https://x.com/home", "https://x.com/i/lists"], "workspace": "1", "x": 12, "width": 576},
    {"title": "Old Video", "urls": ["https://calendar.google.com/calendar/u/0/r", "https://a.example/1", "https://a.example/2"], "workspace": "1", "x": 602, "width": 2826},
    {"title": "dotfiles", "urls": ["https://github.com/me/dotfiles", "https://mail.example/inbox", "https://a.example/1"], "workspace": "11", "x": 1727, "width": 1667}
  ],
  "terminal": null
}
EOF

{ win 0xa firefox "Home / X — Mozilla Firefox"
  win 0xb firefox "A page opened today — Mozilla Firefox"
  win 0xc firefox "Inbox — Mozilla Firefox"; } | clients
{ tabwin "Home / X" https://x.com/home
  tabwin "A page opened today" https://calendar.google.com/calendar/u/0/r https://new.example/today
  tabwin "(2) Inbox" https://mail.example/inbox https://github.com/me/dotfiles https://a.example/1 https://a.example/2; } | session
check "changed active tab is placed by its other tabs" is "$(tplaced 0xb)" '["1",602,2826]'
check "tabs added and removed still match"            is "$(tplaced 0xa)" '["1",12,576]'
check "shared tabs go to the bigger overlap"          is "$(tplaced 0xc)" '["11",1727,1667]'

{ win 0xa firefox "Home / X — Mozilla Firefox"; win 0xb firefox "Elsewhere — Mozilla Firefox"; } | clients
{ tabwin "Home / X" https://x.com/home; tabwin "Elsewhere" https://a.example/1; } | session
check "equal overlap with two slots is left" is "$(tplaced 0xb)" ''

{ win 0xa firefox "Home / X — Mozilla Firefox"; win 0xb firefox "Clone — Mozilla Firefox"; win 0xc firefox "Inbox — Mozilla Firefox"; } | clients
{ tabwin "Home / X" https://x.com/home https://x.com/i/lists
  tabwin "Clone" https://x.com/home
  tabwin "Inbox" https://mail.example/inbox; } | session
check "two windows on one slot: bigger overlap wins" is "$(tplaced 0xa)" '["1",12,576]'
check "the last window and slot left over are paired" is "$(tplaced 0xb)" '["1",602,2826]'

{ win 0xa firefox "Home / X — Mozilla Firefox"; win 0xb firefox "Nothing saved — Mozilla Firefox"; win 0xd firefox "Also new — Mozilla Firefox"; } | clients
{ tabwin "Home / X" https://x.com/home; tabwin "Nothing saved" https://z.example/; tabwin "Also new" https://y.example/; } | session
check "two unmatched windows are both left" is "$(tplaced 0xb)$(tplaced 0xd)" ''

{ win 0xa firefox "Home / X — Mozilla Firefox"; win 0xb firefox "Some Video - YouTube — Mozilla Firefox"; win 0xc firefox "dotfiles — Mozilla Firefox"; } | clients
tabwin "Home / X" https://x.com/home | session
check "snapshot without tabs still matches by title" is "$("$script" plan "$tmp/snapshot.json" "$tmp/clients.json" "" "$tmp/tabs.json" | jq -c 'map(.address)')" '["0xa","0xb","0xc"]'

# 2026-11-30: one restored tab failed to load, so its window title matched neither
# the snapshot nor the session file, which names that tab by its URL.
{ win 0xa firefox "Home / X — Mozilla Firefox"
  win 0xb firefox "Problem loading page — Mozilla Firefox"
  win 0xc firefox "Inbox — Mozilla Firefox"; } | clients
{ tabwin "Inbox" https://mail.example/inbox https://github.com/me/dotfiles
  tabwin "http://127.0.0.1:8137/" https://calendar.google.com/calendar/u/0/r https://a.example/2
  tabwin "Home / X" https://x.com/home; } | session
check "window whose title is not in the session is paired by elimination" is "$(tplaced 0xb)" '["1",602,2826]'
check "and the windows with known titles still go by their tabs"          is "$(tplaced 0xa)$(tplaced 0xc)" '["1",12,576]["11",1727,1667]'

echo "== compose"
# What snapshot writes, from a window list and the session's tabs.
saved() { "$script" compose "$tmp/clients.json" "$tmp/tabs.json" "${2:-}" | jq -c --arg t "$1" '.firefox[] | select(.title == $t) | .urls'; }
{ win 0xa firefox "Home / X — Mozilla Firefox"
  win 0xb firefox "Keybind Planner — Mozilla Firefox"
  win 0xc firefox "(2) Inbox — Mozilla Firefox"
  win 0xe com.mitchellh.ghostty "desktop: dotfiles"; } | clients
{ tabwin "Home / X" https://x.com/home
  tabwin "Stale title" https://a.example/1 https://a.example/2
  tabwin "Inbox" https://mail.example/inbox; } | session
check "window gets the tabs of the session entry with its title" is "$(saved Inbox)" '["https://mail.example/inbox"]'
check "one window off the session's titles gets the entry left over" is "$(saved "Keybind Planner")" '["https://a.example/1","https://a.example/2"]'
check "spot is recorded" is "$("$script" compose "$tmp/clients.json" "$tmp/tabs.json" | jq -c '.firefox[0] | [.workspace, .x, .width]')" '["1",0,100]'
check "terminal is recorded by address" is "$("$script" compose "$tmp/clients.json" "$tmp/tabs.json" 0xe | jq -c '.terminal')" '{"class":"com.mitchellh.ghostty","workspace":"1","x":0,"width":100}'
check "no terminal address leaves it null" is "$("$script" compose "$tmp/clients.json" "$tmp/tabs.json" | jq -c '.terminal')" 'null'
{ tabwin "Home / X" https://x.com/home
  tabwin "Stale title" https://a.example/1
  tabwin "Another stale title" https://mail.example/inbox; } | session
check "two windows off the session's titles get no tabs" is "$(saved "Keybind Planner")$(saved Inbox)" '[][]'

echo "== tabs"
# A mozlz4 file is a magic, a length, then one LZ4 block; a block of literals only is valid.
python3 - "$tmp/session.jsonlz4" <<'EOF'
import json, sys
tab = lambda title, url, **kw: {"entries": [{"url": "https://old.example/", "title": "old"}, {"url": url, "title": title}], "index": 2, **kw}
body = json.dumps({"windows": [
    {"selected": 2, "tabs": [tab("Calendar", "https://calendar.google.com/calendar/u/0/r/week?pli=1#x", pinned=True),
                             tab("Watching", "https://video.example/watch?v=abc"),
                             tab("Also watching", "https://video.example/watch?v=def")]},
    {"selected": 1, "tabs": [tab("Home / X", "https://x.com/home")]},
]}).encode()
n, ext = len(body) - 15, b""
while n >= 255: ext += b"\xff"; n -= 255
open(sys.argv[1], "wb").write(b"mozLz40\0" + len(body).to_bytes(4, "little") + b"\xf0" + ext + bytes([n]) + body)
EOF
check "tabs lists each window's active title and tab urls" is "$("$script" tabs "$tmp/session.jsonlz4" | jq -c .)" \
  '[{"title":"Watching","urls":["https://calendar.google.com/calendar/u/0/r/week","https://video.example/watch"]},{"title":"Home / X","urls":["https://x.com/home"]}]'
echo junk > "$tmp/junk.jsonlz4"
check "tabs rejects a file that is not a session" bash -c '! "$0" tabs "$1" 2>/dev/null' "$script" "$tmp/junk.jsonlz4"

echo "== repair"
mozlz4() { # <file> <json>
  python3 - "$@" <<'EOF'
import sys
body = sys.argv[2].encode()
n, ext = len(body) - 15, b""
while n >= 255: ext += b"\xff"; n -= 255
open(sys.argv[1], "wb").write(b"mozLz40\0" + len(body).to_bytes(4, "little") + b"\xf0" + ext + bytes([n]) + body)
EOF
}
w() { # <title> [closedAt]
  jq -cn --arg t "$1" --arg c "${2:-}" '{selected: 1, tabs: [{index: 1, entries: [{url: "https://\($t).example/", title: $t}]}]}
    + (if $c == "" then {} else {closedAt: ($c | tonumber), closedId: 7} end)'
}
titles() { "$script" tabs "$1" | jq -c 'map(.title)'; }
# Shut down window by window: x was last, a and b went in the two seconds before it.
mozlz4 "$tmp/unclean.jsonlz4" "$(jq -cn --argjson x "$(w x)" --argjson a "$(w a 999500)" --argjson b "$(w b 998000)" --argjson old "$(w old 500000)" \
  '{session: {lastUpdate: 1000000}, windows: [$x], _closedWindows: [$a, $b, $old]}')"
"$script" repair "$tmp/unclean.jsonlz4" > "$tmp/repair.out"
check "windows closed in the last seconds are open again, oldest first" is "$(titles "$tmp/unclean.jsonlz4")" '["x","b","a"]'
check "repair says how many it reopened" is "$(cat "$tmp/repair.out")" 2
cp "$tmp/unclean.jsonlz4" "$tmp/repaired.jsonlz4"
"$script" repair "$tmp/unclean.jsonlz4" > /dev/null
check "a window closed long before stays closed, and a second repair changes nothing" cmp -s "$tmp/unclean.jsonlz4" "$tmp/repaired.jsonlz4"
mozlz4 "$tmp/edge.jsonlz4" "$(jq -cn --argjson x "$(w x)" --argjson a "$(w a 994000)" '{session: {lastUpdate: 1000000}, windows: [$x], _closedWindows: [$a]}')"
"$script" repair "$tmp/edge.jsonlz4" > /dev/null
check "a window closed 6 seconds before the end stays closed" is "$(titles "$tmp/edge.jsonlz4")" '["x"]'
mozlz4 "$tmp/clean.jsonlz4" "$(jq -cn --argjson x "$(w x)" --argjson y "$(w y)" '{session: {lastUpdate: 1000000}, windows: [$x, $y]}')"
cp "$tmp/clean.jsonlz4" "$tmp/clean.orig"
check "a clean quit reopens nothing" is "$("$script" repair "$tmp/clean.jsonlz4")" 0
check "and its file is left untouched" cmp -s "$tmp/clean.jsonlz4" "$tmp/clean.orig"
check "repair rejects a file that is not a session" bash -c '! "$0" repair "$1" 2>/dev/null' "$script" "$tmp/junk.jsonlz4"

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
check "repair with no session file is not an error" is "$("$script" repair)" 0

echo "== autosnapshot"
state=$XDG_STATE_HOME/firefox-session
mkdir -p "$tmp/bin" "$state"
printf '#!/bin/bash\ncat "$STUB_CLIENTS"\n' > "$tmp/bin/hyprctl"
printf '#!/bin/bash\nexit 1\n' > "$tmp/bin/pgrep"
chmod +x "$tmp/bin"/*
export PATH=$tmp/bin:$PATH STUB_CLIENTS=$tmp/clients.json
echo '{"firefox":["kept"]}' > "$state/snapshot.json"
win 0xe com.mitchellh.ghostty "shell" | clients
"$script" autosnapshot
check "no Firefox window: the snapshot is kept" is "$(jq -c .firefox "$state/snapshot.json")" '["kept"]'
win 0xa firefox "Home / X — Mozilla Firefox" | clients
flock "$state/restore.lock" "$script" autosnapshot
check "a restore in progress: the snapshot is kept" is "$(jq -c .firefox "$state/snapshot.json")" '["kept"]'
"$script" autosnapshot
check "otherwise the open windows are recorded" is "$(jq -c '.firefox | map(.title)' "$state/snapshot.json")" '["Home / X"]'

echo "== exit"
printf '#!/bin/bash\necho "$*" > "$STUB_OMARCHY"\n' > "$tmp/bin/omarchy"
chmod +x "$tmp/bin/omarchy"
export STUB_OMARCHY=$tmp/omarchy.args
win 0xe com.mitchellh.ghostty "shell" | clients
echo '{"firefox":["kept"]}' > "$state/snapshot.json"
for action in reboot firmware shutdown logout; do
  rm -f "$STUB_OMARCHY"; "$script" exit "$action" 2>/dev/null
  check "exit $action hands off to omarchy system $action" is "$(cat "$STUB_OMARCHY" 2>/dev/null)" "system $action"
done
check "exit with Firefox closed: the snapshot is kept" is "$(jq -c .firefox "$state/snapshot.json")" '["kept"]'
rm -f "$STUB_OMARCHY"
check "exit with an unknown action fails" bash -c '! "$0" exit hibernate 2>/dev/null' "$script"
check "and hands nothing off" test ! -e "$STUB_OMARCHY"

exit $fail
