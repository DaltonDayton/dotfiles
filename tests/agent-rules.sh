#!/usr/bin/env bash
# Behavior of features/agent-rules/{setup,off} and features/agent-browser/{setup,off}
# in a throwaway HOME with stubbed claude and omarchy: Claude Code's own files
# are changed only where they differ, and what else they hold is kept.
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
fail=0
check() { # <name> <got> <want>
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fail=1; fi
}

# Prints every `run:` and `say:` line, then the file the script manages as
# compact sorted JSON. <initial> is that file's content, or MISSING. @HOME@
# stands for the scenario's HOME on the way in and out.
scenario() { # <feature> <setup|off> <has_claude:1|0> <initial>
  (
    T=$(mktemp -d); trap 'rm -r "$T"' EXIT
    HOME=$T XDG_CONFIG_HOME=$T/.config; mkdir -p "$T/.claude" "$T/.agents"
    touch "$T/.agents/AGENTS.md"; ln -s "$T/.agents/AGENTS.md" "$T/.claude/CLAUDE.md"   # as Omarchy links it
    case $1 in agent-rules) file=$T/.claude/settings.json ;; agent-browser) file=$T/.claude.json ;; esac
    [[ $4 == MISSING ]] || printf '%s\n' "${4//@HOME@/$T}" > "$file"
    say() { echo "say: ${*//$T/~}"; }
    run() { echo "run: ${*//$T/~}"; "$@"; }
    omarchy() { echo "unexpected: omarchy $*"; }
    claude() {
      case "$1 $2" in
        "mcp add-json") jq --argjson v "$6" '.mcpServers["chrome-devtools"] = $v' "$file" > "$file.t" && mv "$file.t" "$file" ;;
        "mcp remove") jq 'del(.mcpServers["chrome-devtools"])' "$file" > "$file.t" && mv "$file.t" "$file" ;;
        *) echo "unexpected: claude $*" ;;
      esac
    }
    if [[ $3 == 0 ]]; then
      unset -f claude; mkdir "$T/bin"
      for cmd in jq cat rm mkdir dirname; do ln -s "$(command -v "$cmd")" "$T/bin/$cmd"; done
      PATH=$T/bin
    fi
    FEATURE=$repo/features/$1
    eval "$(<"$FEATURE/$2")"
    if [[ -f $file ]]; then json=$(jq -c -S . "$file"); echo "JSON:${json//$T/@HOME@}"; else echo "JSON:MISSING"; fi
  ) 2>&1
}
json() { tail -1 <<<"$1"; }
quiet() { grep -v '^JSON:' <<<"$1"; }

mine='{"attribution":{"commit":"","pr":"","sessionUrl":false},"editorMode":"vim","outputStyle":"Concise","permissions":{"deny":["AskUserQuestion"]},"theme":"auto","timeFormat":"24-hour"}'
theirs='{"enabledPlugins":{"x":true},"permissions":{"allow":["Read"],"deny":["WebFetch"]},"theme":"dark"}'
merged='{"attribution":{"commit":"","pr":"","sessionUrl":false},"editorMode":"vim","enabledPlugins":{"x":true},"outputStyle":"Concise","permissions":{"allow":["Read"],"deny":["WebFetch","AskUserQuestion"]},"theme":"auto","timeFormat":"24-hour"}'

out=$(scenario agent-rules setup 1 MISSING)
check "settings: created when missing" "$(json "$out")" "JSON:$mine"
out=$(scenario agent-rules setup 1 "$theirs")
check "settings: merged, other keys and deny entries kept" "$(json "$out")" "JSON:$merged"
check "settings: the merge is reported once" "$(grep -c '^say: claude: merged' <<<"$out")" "1"
out=$(scenario agent-rules setup 1 "$merged")
check "settings: rerun is silent" "$(quiet "$out")" ""
out=$(scenario agent-rules setup 0 MISSING)
check "settings: skipped when claude is missing" "$out" "JSON:MISSING"
out=$(scenario agent-rules off 1 "$merged")
check "settings: off takes back only what setup merged" "$(json "$out")" \
  'JSON:{"enabledPlugins":{"x":true},"permissions":{"allow":["Read"],"deny":["WebFetch"]}}'
out=$(scenario agent-rules off 1 "$(jq -c '.theme = "dark"' <<<"$merged")")
check "settings: off leaves a key changed since" "$(jq -r .theme <<<"${out##*JSON:}")" "dark"
out=$(scenario agent-rules off 1 '{"model":"opus"}')
check "settings: rerun off is silent" "$out" 'JSON:{"model":"opus"}'

server() { jq -c '.mcpServers["chrome-devtools"].args' <<<"${1##*JSON:}"; }
args='["-y","chrome-devtools-mcp@latest","--executablePath","/usr/bin/chromium","--userDataDir","@HOME@/.cache/agent-browser","--chromeArg=--class=agent-browser"]'
out=$(scenario agent-browser setup 1 '{"mcpServers":{"other":{"command":"x"}}}')
check "browser: server added, others kept" "$(grep -c '^run: claude mcp add-json' <<<"$out"):$(jq -c '.mcpServers | keys' <<<"${out##*JSON:}")" '1:["chrome-devtools","other"]'
check "browser: profile dir is under this HOME" "$(server "$out")" "$args"
synced=${out##*JSON:}
out=$(scenario agent-browser setup 1 "$synced")
check "browser: rerun is silent" "$(quiet "$out")" ""
out=$(scenario agent-browser setup 1 '{"mcpServers":{"chrome-devtools":{"command":"old"}}}')
check "browser: a different entry is replaced" "$(grep -c '^run: claude mcp' <<<"$out")" "2"
out=$(scenario agent-browser setup 0 MISSING)
check "browser: skipped when claude is missing" "$out" "JSON:MISSING"
out=$(scenario agent-browser off 1 "$synced")
check "browser: off removes the server" "$(jq -c '.mcpServers | keys' <<<"${out##*JSON:}")" '["other"]'
out=$(scenario agent-browser off 1 '{}')
check "browser: rerun off is silent" "$out" "JSON:{}"

exit "$fail"
