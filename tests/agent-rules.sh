#!/usr/bin/env bash
# Behavior of features/agent-rules/setup with a stubbed omarchy: it asks
# Omarchy to link ~/.agents/AGENTS.md for each installed harness that lacks
# the link, by name, and stays silent otherwise.
set -uo pipefail
source "$(dirname "$0")/../lib/test.sh"

# <harnesses> lists the installed commands, <linked> the ones whose
# instructions file already is the link. Prints every `run:` and `say:` line.
scenario() { # <harnesses> <linked>
  (
    T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
    export HOME=$T XDG_CONFIG_HOME=$T/.config STATE=$T/state
    mkdir -p "$T/.agents" "$STATE"; touch "$T/.agents/AGENTS.md"
    declare -A at=([claude]=$T/.claude/CLAUDE.md [agy]=$T/.gemini/config/AGENTS.md [opencode]=$T/.config/opencode/AGENTS.md)
    for h in $2; do mkdir -p "${at[$h]%/*}"; ln -s "$T/.agents/AGENTS.md" "${at[$h]}"; done
    mkdir -p "$T/.config/opencode"   # a directory alone does not make a harness
    sandbox_path "$T/bin"
    say() { echo "say: $*"; }
    run() { echo "run: $*"; }
    omarchy() { :; }; claude() { :; }; agy() { :; }; opencode() { :; }
    for h in claude agy opencode omarchy; do [[ " $1 " == *" $h "* ]] || unset -f "$h"; done
    feature_script agent-rules setup
  ) 2>&1
}

check "every installed harness linked: silent" "$(scenario "omarchy claude agy opencode" "claude agy opencode")" ""
check "an unlinked harness is linked by name" "$(scenario "omarchy claude agy opencode" "claude")" \
  "run: omarchy agent instructions agy opencode"
check "a harness that is not installed is not asked for, even if its directory exists" \
  "$(scenario "omarchy claude" "claude")" ""
check "a fresh machine links what is installed" "$(scenario "omarchy claude agy" "")" \
  "run: omarchy agent instructions claude agy"
check "no omarchy: nothing to do" "$(scenario "claude" "")" ""

exit "$fail"
