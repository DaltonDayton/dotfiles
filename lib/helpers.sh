# Sourced by install.sh, and by the tests so that they run a feature's scripts
# the way an install does. The caller provides `say`, `run`, `die`, $REPO and
# $STATE.
#
# A feature's `setup` and `off` can call everything here. Each helper checks
# before acting and only reports when it changed something, which keeps reruns
# silent.

# For `cmd | grep -q …`, which fails under pipefail when grep exits on its
# match before cmd is done writing (cmd dies of SIGPIPE), and so reads as "no
# match". This takes all of stdin first.
has_line() { # <grep args...>, stdin: the text to search
  local out; out=$(cat)
  grep -q "$@" <<<"$out"
}

ensure_line() { # <file> <line>
  grep -qxF -- "$2" "$1" 2>/dev/null && return 0
  printf '\n%s\n' "$2" >> "$1"
  say "added to $1: $2"
}
remove_line() { # <file> <line>
  grep -qxF -- "$2" "$1" 2>/dev/null || return 0
  local tmp; tmp=$(mktemp)
  grep -vxF -- "$2" "$1" > "$tmp" || true          # `|| true`: grep exits 1 when nothing is left
  cat "$tmp" > "$1" && rm "$tmp"                    # cat, not mv: keeps the file's inode, mode and any symlink
  say "removed from $1: $2"
}
ensure_block() { # <file> <header> <line>: e.g. a git [include] section
  grep -qxF -- "$3" "$1" 2>/dev/null && return 0
  printf '\n%s\n%s\n' "$2" "$3" >> "$1"
  say "added to $1: $2 $3"
}
remove_block() { # <file> <header> <line>: drops the line and the header just above it
  grep -qxF -- "$3" "$1" 2>/dev/null || return 0
  local tmp; tmp=$(mktemp)
  # Buffer the whole file, then print it back skipping a header+line pair.
  awk -v h="$2" -v l="$3" '
    { lines[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (lines[i] == h && lines[i + 1] == l) { i++; continue }
        print lines[i]
      }
    }' "$1" > "$tmp"
  cat "$tmp" > "$1" && rm "$tmp"
  say "removed from $1: $2 $3"
}

# Bar settings go through `omarchy bar set`, but that command rewrites
# shell.json unconditionally, so read the current value first and only call
# it on a real difference. Values are compared as compact JSON, so `true` and
# `"true"` differ and spacing does not.
SHELL_JSON=$HOME/.config/omarchy/shell.json
bar_value() { # <id> <key>: current value as compact JSON, or null
  jq -c --arg id "$1" --arg key "$2" \
    'first(.bar.layout[]?[]? | objects | select(.id == $id) | .[$key]) // null' "$SHELL_JSON"
}
bar_set() { # <id> <key> <value> [--json]: only when it differs
  local want
  if [[ ${4:-} == --json ]]; then want=$(jq -c . <<<"$3"); else want=$(jq -cn --arg v "$3" '$v'); fi
  [[ $(bar_value "$1" "$2") == "$want" ]] && return 0
  say "run: omarchy bar set $*"; omarchy bar set "$@" >/dev/null
}

# Menu rows live in one user file that the shell merges over Omarchy's menu,
# field by field, so a row here can add an entry or override part of a stock
# one. Several features share the file, so it is edited per id instead of
# linked. jq writes it back as plain JSON, which is still valid JSONC.
MENU_JSON=$HOME/.config/omarchy/extensions/omarchy-menu.jsonc
# Omarchy ships the file as a template of `//` comment lines, which jq cannot
# read. Those lines are skipped, so the first row written drops them.
menu_read() { # [jq args...]: the file as JSON; fails when it still isn't
  grep -v '^[[:space:]]*//' "$MENU_JSON" 2>/dev/null | jq "$@" 2>/dev/null
}
menu_set() { # <id> <json>: only when it differs
  local want next; want=$(jq -c . <<<"$2")
  [[ ! -L $MENU_JSON && $(menu_read -c --arg id "$1" '.[$id] // null') == "$want" ]] && return 0
  [[ -L $MENU_JSON ]] && rm -- "$MENU_JSON"       # a link from before the file was shared
  [[ -f $MENU_JSON ]] || { mkdir -p "$(dirname "$MENU_JSON")"; echo '{}' > "$MENU_JSON"; }
  next=$(menu_read --arg id "$1" --argjson v "$want" '.[$id] = $v') || die "$MENU_JSON is not plain JSON"
  printf '%s\n' "$next" > "$MENU_JSON"
  say "menu: set $1"
}
menu_drop() { # <id>
  [[ -f $MENU_JSON && ! -L $MENU_JSON ]] && menu_read -e --arg id "$1" 'has($id)' >/dev/null || return 0
  local next; next=$(menu_read --arg id "$1" 'del(.[$id])')
  printf '%s\n' "$next" > "$MENU_JSON"
  say "menu: dropped $1"
}

# For a JSON file another program owns and rewrites: applies a jq filter and
# writes only on a real difference, keeping the key order and the file's inode.
# A missing or blank file counts as {}. Invalid JSON stops the install.
json_edit() { # <file> <message> <jq args...>
  local file=$1 msg=$2 cur='{}' next tmp; shift 2
  [[ -f $file ]] && cur=$(<"$file")
  [[ -n ${cur//[[:space:]]/} ]] || cur='{}'
  next=$(jq "$@" <<<"$cur")
  [[ $(jq -c -S . <<<"$cur") == "$(jq -c -S . <<<"$next")" ]] && return 0
  mkdir -p "$(dirname "$file")"
  tmp=$(mktemp)
  printf '%s\n' "$next" > "$tmp"
  cat "$tmp" > "$file"
  rm "$tmp"
  say "$msg"
}

# Runs a feature's `setup` or `off` in a subshell with the helpers above
# available, $FEATURE pointing at the feature directory, and $CHANGED set to 1
# when the feature's links were just created or changed (so setup can do
# first-time work only).
run_script() { # <feature> <setup|off> <changed>
  local s=$REPO/features/$1/$2
  [[ -f $s ]] || return 0
  # Not `( … ) || die`: bash ignores set -e inside anything on the left of ||,
  # so a failing command in the script would go unnoticed.
  local rc
  set +e
  # The trailing `:` keeps a final `[[ … ]] && cmd` from counting as a failure.
  ( set -e; FEATURE=$REPO/features/$1 CHANGED=$3; eval "$(<"$s")"$'\n:' )
  rc=$?
  set -e
  (( rc == 0 )) || die "$1/$2 failed (exit $rc)"
}
