#!/usr/bin/env bash
# Behavior of features/pstack/{setup,off} against stubbed claude, agy, npx and
# opencode: a missing Antigravity or OpenCode is installed through Omarchy,
# each harness gets the plugin once, a rerun is silent, opencode.json keeps
# what else it holds, and off removes pstack but not the harness.
set -uo pipefail
source "$(dirname "$0")/../lib/test.sh"

PLUGIN='github:michael-denyer/pstack-claude#main'
synced_early='{"instructions":["~/.config/opencode/pstack-models.md"]}'

# Prints every `run:` and `say:` line, then opencode.json as `JSON:<compact>`
# in the file's own key order. <harnesses> lists the commands that exist
# (`installer` is Omarchy's omarchy-install-ai-cli, which makes a missing
# harness exist); <installed> says whether each already has the plugin.
scenario() { # <setup|off> <harnesses> <installed:1|0> [opencode.json|MISSING]
  (
    T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
    export HOME=$T/home XDG_CONFIG_HOME=$T/cfg STATE=$T/state
    cfg=$XDG_CONFIG_HOME/opencode/opencode.json
    mkdir -p "${cfg%/*}" "$HOME" "$STATE"
    [[ ${4:-MISSING} == MISSING ]] || printf '%s\n' "$4" > "$cfg"
    for f in claude.plugin claude.market agy.plugin; do echo "$3" > "$T/$f"; done
    if [[ $3 == 1 ]]; then echo "$PLUGIN" > "$T/oc.plugins"; else echo "No plugins found" > "$T/oc.plugins"; fi
    sandbox_path "$T/bin"
    say() { echo "say: ${*//$T/T}"; }
    run() { echo "run: $*"; "$@"; }
    claude() {
      case "$*" in
        "plugin list") [[ $(<"$T/claude.plugin") == 1 ]] && echo "  ❯ pstack@pstack-claude" ;;
        "plugin marketplace list") [[ $(<"$T/claude.market") == 1 ]] && echo "  ❯ pstack-claude" ;;
        "plugin marketplace add michael-denyer/pstack-claude") echo 1 > "$T/claude.market" ;;
        "plugin install pstack@pstack-claude") echo 1 > "$T/claude.plugin" ;;
        "plugin uninstall pstack@pstack-claude") echo 0 > "$T/claude.plugin" ;;
        "plugin marketplace remove pstack-claude") echo 0 > "$T/claude.market" ;;
        *) echo "unexpected: claude $*" ;;
      esac
    }
    agy() {
      case "$*" in
        "plugin list") [[ $(<"$T/agy.plugin") == 1 ]] && echo "- pstack (enabled, 1.0.0)" ;;
        "plugin uninstall pstack") echo 0 > "$T/agy.plugin" ;;
        *) echo "unexpected: agy $*" ;;
      esac
    }
    npx() {
      case "$*" in
        "-y open-pstack --only agy --yes") echo 1 > "$T/agy.plugin" ;;
        *) echo "unexpected: npx $*" ;;
      esac
    }
    opencode() {
      case "$1 ${2:-}" in
        "plugin list") cat "$T/oc.plugins" ;;
        "plugin add") printf '%s\n' "$3" >> "$T/oc.plugins" ;;
        "plugin remove") grep -vxF -- "$3" "$T/oc.plugins" > "$T/oc.tmp" || true; mv "$T/oc.tmp" "$T/oc.plugins" ;;
        *) echo "unexpected: opencode $*" ;;
      esac
    }
    declare -A stub
    omarchy-install-ai-cli() { eval "${stub[$1]}"; }
    for h in claude agy npx opencode; do
      stub[$h]=$(declare -f "$h")
      [[ " $2 " == *" $h "* ]] || unset -f "$h"
    done
    [[ " $2 " == *" installer "* ]] || unset -f omarchy-install-ai-cli
    feature_script pstack "$1"
    if [[ -f $cfg ]]; then echo "JSON:$(jq -c . "$cfg")"; else echo "JSON:MISSING"; fi
  ) 2>&1
}
quiet() { grep -v '^JSON:' <<<"$1"; }
json() { tail -1 <<<"$1"; }

check "claude: fresh setup adds marketplace then plugin" "$(quiet "$(scenario setup claude 0)")" \
  $'run: claude plugin marketplace add michael-denyer/pstack-claude\nrun: claude plugin install pstack@pstack-claude'
check "claude: rerun setup is silent" "$(quiet "$(scenario setup claude 1)")" ""
check "claude: off removes plugin then marketplace" "$(quiet "$(scenario off claude 1)")" \
  $'run: claude plugin uninstall pstack@pstack-claude\nrun: claude plugin marketplace remove pstack-claude'
check "claude: rerun off is silent" "$(quiet "$(scenario off claude 0)")" ""

check "agy: fresh setup installs through open-pstack" "$(quiet "$(scenario setup "agy npx" 0)")" \
  "run: npx -y open-pstack --only agy --yes"
check "agy: rerun setup is silent" "$(quiet "$(scenario setup "agy npx" 1)")" ""
check "agy: setup explains a missing npx" "$(quiet "$(scenario setup agy 0)")" \
  "say: note: npx is missing, so pstack was not installed for agy. Install node, then rerun"
check "agy: off uninstalls the plugin" "$(quiet "$(scenario off agy 1)")" "run: agy plugin uninstall pstack"
check "agy: rerun off is silent" "$(quiet "$(scenario off agy 0)")" ""

check "nothing installed and no Omarchy installer: setup does nothing" "$(scenario setup "" 0)" "JSON:MISSING"
check "nothing installed: off does nothing" "$(scenario off "installer" 1)" "JSON:MISSING"
check "missing Antigravity and OpenCode are installed, then given pstack; Claude Code is not installed" \
  "$(quiet "$(scenario setup "installer npx" 0)" | grep '^run:' | cut -d' ' -f2-3 | tr '\n' ' ')" \
  "omarchy-install-ai-cli agy npx -y omarchy-install-ai-cli opencode opencode plugin "
check "installed harnesses are not installed again" "$(quiet "$(scenario setup "installer claude agy npx opencode" 1 "$synced_early")" | grep -c omarchy-install)" "0"
check "every harness: one setup covers all three" "$(quiet "$(scenario setup "claude agy npx opencode" 0)" | cut -d' ' -f1-2 | tr '\n' ' ')" \
  "run: claude run: claude run: npx run: opencode say: opencode: "

base='{"$schema":"https://opencode.ai/config.json","autoupdate":false}'
synced='{"$schema":"https://opencode.ai/config.json","autoupdate":false,"instructions":["~/.config/opencode/pstack-models.md"]}'
extra='{"$schema":"https://opencode.ai/config.json","autoupdate":false,"instructions":["~/custom.md"]}'
extra_synced='{"$schema":"https://opencode.ai/config.json","autoupdate":false,"instructions":["~/custom.md","~/.config/opencode/pstack-models.md"]}'
legacy='{"$schema":"https://opencode.ai/config.json","autoupdate":false,"instructions":["~/.config/opencode/pstack-models.md","~/.config/opencode/omarchy.md"]}'

out=$(scenario setup opencode 0 "$base")
check "opencode: fresh setup adds the plugin and says what it wired" "$(quiet "$out")" \
  "run: opencode plugin add $PLUGIN"$'\n'"say: opencode: wired pstack instructions in T/cfg/opencode/opencode.json"
check "opencode: fresh setup adds the instruction" "$(json "$out")" "JSON:$synced"
check "opencode: rerun setup is silent and keeps the file" "$(scenario setup opencode 1 "$synced")" "JSON:$synced"
check "opencode: setup keeps other instructions" "$(json "$(scenario setup opencode 1 "$extra")")" "JSON:$extra_synced"
check "opencode: setup keeps the file's key order" "$(json "$(scenario setup opencode 1 '{"z":1,"autoupdate":false,"a":2}')")" \
  'JSON:{"z":1,"autoupdate":false,"a":2,"instructions":["~/.config/opencode/pstack-models.md"]}'
check "opencode: setup drops the retired omarchy.md entry" "$(json "$(scenario setup opencode 1 "$legacy")")" "JSON:$synced"
check "opencode: setup creates a missing opencode.json" "$(json "$(scenario setup opencode 0 MISSING)")" \
  'JSON:{"$schema":"https://opencode.ai/config.json","instructions":["~/.config/opencode/pstack-models.md"]}'
check "opencode: invalid JSON stops the install, file untouched" "$(scenario setup opencode 1 '{not json' | grep -c -e '^die: pstack/setup failed' -e '^say:')" "1"

out=$(scenario off opencode 1 "$synced")
check "opencode: off removes the plugin" "$(grep -c "^run: opencode plugin remove $PLUGIN$" <<<"$out")" "1"
check "opencode: off drops the empty instructions key" "$(json "$out")" "JSON:$base"
check "opencode: off still drops a leftover omarchy.md entry" "$(json "$(scenario off opencode 1 "$legacy")")" "JSON:$base"
check "opencode: off keeps other instructions" "$(json "$(scenario off opencode 1 "$extra_synced")")" "JSON:$extra"
check "opencode: rerun off is silent" "$(scenario off opencode 0 "$base")" "JSON:$base"

exit "$fail"
