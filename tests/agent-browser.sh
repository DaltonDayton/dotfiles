#!/usr/bin/env bash
# Behavior of features/agent-browser/{setup,off} in a throwaway HOME with a
# stubbed claude: the chrome-devtools MCP server is registered once in
# ~/.claude.json, other servers are kept, and off removes it.
set -uo pipefail
source "$(dirname "$0")/../lib/test.sh"

# Prints every `run:` line, then ~/.claude.json as `JSON:<compact, sorted>`.
# @HOME@ stands for the scenario's HOME on the way in and out.
scenario() { # <setup|off> <has_claude:1|0> <initial|MISSING>
  (
    T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
    export HOME=$T STATE=$T/state
    file=$T/.claude.json; mkdir -p "$STATE"
    [[ $3 == MISSING ]] || printf '%s\n' "${3//@HOME@/$T}" > "$file"
    sandbox_path "$T/bin"
    say() { echo "say: $*"; }
    run() { echo "run: ${*//$T/@HOME@}"; "$@"; }
    claude() {
      [[ -s $file ]] || echo '{}' > "$file"
      case "$1 $2" in
        "mcp add-json") jq --argjson v "$6" '.mcpServers["chrome-devtools"] = $v' "$file" > "$file.t" && mv "$file.t" "$file" ;;
        "mcp remove") jq 'del(.mcpServers["chrome-devtools"])' "$file" > "$file.t" && mv "$file.t" "$file" ;;
        *) echo "unexpected: claude $*" ;;
      esac
    }
    [[ $2 == 1 ]] || unset -f claude
    feature_script agent-browser "$1"
    if [[ -f $file ]]; then json=$(jq -c -S . "$file"); echo "JSON:${json//$T/@HOME@}"; else echo "JSON:MISSING"; fi
  ) 2>&1
}
quiet() { grep -v '^JSON:' <<<"$1"; }
state() { tail -1 <<<"$1" | cut -c6-; }

out=$(scenario setup 1 '{"mcpServers":{"other":{"command":"x"}}}')
check "server added once, others kept" "$(grep -c '^run: claude mcp add-json' <<<"$out"):$(state "$out" | jq -c '.mcpServers | keys')" '1:["chrome-devtools","other"]'
check "it runs the agent-browser Chromium with a profile under this HOME" "$(state "$out" | jq -c '.mcpServers["chrome-devtools"].args')" \
  '["-y","chrome-devtools-mcp@latest","--executablePath","/usr/bin/chromium","--userDataDir","@HOME@/.cache/agent-browser","--chromeArg=--class=agent-browser"]'
synced=$(state "$out")
check "rerun is silent" "$(quiet "$(scenario setup 1 "$synced")")" ""
check "a different entry is replaced" "$(scenario setup 1 '{"mcpServers":{"chrome-devtools":{"command":"old"}}}' | grep -c '^run: claude mcp')" "2"
check "no ~/.claude.json yet: added, nothing removed" "$(scenario setup 1 MISSING | grep '^run:' | cut -d' ' -f2-4)" "claude mcp add-json"
check "an empty ~/.claude.json: added, nothing removed" "$(scenario setup 1 '' | grep '^run:' | cut -d' ' -f2-4)" "claude mcp add-json"
check "skipped when claude is not installed" "$(scenario setup 0 MISSING)" "JSON:MISSING"
check "off removes the server and keeps the others" "$(state "$(scenario off 1 "$synced")" | jq -c '.mcpServers | keys')" '["other"]'
check "rerun off is silent" "$(scenario off 1 '{}')" "JSON:{}"

exit "$fail"
