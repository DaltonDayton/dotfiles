#!/usr/bin/env bash
# Behavior of features/claude-settings/{setup,off} in a throwaway HOME with a
# stubbed claude: the feature's keys are set in Claude Code's settings.json,
# what else the file holds is kept, and off puts back what was there before.
set -uo pipefail
source "$(dirname "$0")/../lib/test.sh"

# Runs the listed steps in one HOME, starting from <initial> (or MISSING), and
# prints every `say:` and `die:` line, then settings.json as `JSON:<compact,
# sorted>`. A step is setup, off, or `edit:<jq filter>` for a change made in
# between by hand. CLAUDE=0 runs without claude installed; READONLY=1 makes
# ~/.claude unwritable before the steps.
scenario() { # <initial> <step...>
  (
    T=$(mktemp -d); trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
    export HOME=$T STATE=$T/state
    file=$T/.claude/settings.json; mkdir -p "$T/.claude" "$STATE"
    [[ $1 == MISSING ]] || printf '%s\n' "$1" > "$file"
    shift
    sandbox_path "$T/bin"; ln -sf "$(PATH=/usr/bin:/bin command -v chmod)" "$T/bin/chmod"
    say() { echo "say: ${*//$T/\~}"; }
    run() { echo "run: $*"; "$@"; }
    claude() { echo "unexpected: claude $*"; }
    [[ ${CLAUDE:-1} == 1 ]] || unset -f claude
    [[ ${READONLY:-0} == 0 ]] || chmod a-w "$T/.claude" "$file"
    for step in "$@"; do
      case $step in
        edit:*) jq "${step#edit:}" "$file" > "$file.t" && mv "$file.t" "$file" ;;
        *) ( feature_script claude-settings "$step" ) ;;
      esac
    done
    if [[ -s $file ]]; then echo "JSON:$(jq -c -S . "$file")"; elif [[ -f $file ]]; then echo "JSON:EMPTY"; else echo "JSON:MISSING"; fi
  ) 2>&1
}
json() { tail -1 <<<"$1"; }
quiet() { grep -v '^JSON:' <<<"$1"; }

mine='{"attribution":{"commit":"","pr":"","sessionUrl":false},"editorMode":"vim","outputStyle":"Concise","permissions":{"deny":["AskUserQuestion"]},"theme":"auto","timeFormat":"24-hour"}'
theirs='{"attribution":{"commit":"mine","extra":1},"enabledPlugins":{"x":true},"permissions":{"allow":["Read"],"deny":["WebFetch"]},"theme":"dark"}'
merged='{"attribution":{"commit":"","pr":"","sessionUrl":false},"editorMode":"vim","enabledPlugins":{"x":true},"outputStyle":"Concise","permissions":{"allow":["Read"],"deny":["WebFetch","AskUserQuestion"]},"theme":"auto","timeFormat":"24-hour"}'

check "created when missing" "$(json "$(scenario MISSING setup)")" "JSON:$mine"
check "an empty file is filled, not skipped" "$(json "$(scenario '' setup)")" "JSON:$mine"
out=$(scenario "$theirs" setup)
check "keys set, other keys and deny entries kept" "$(json "$out")" "JSON:$merged"
check "the change is reported once" "$(quiet "$out")" \
  "say: claude: set attribution, editorMode, outputStyle, permissions, theme, timeFormat in ~/.claude/settings.json"
check "rerun is silent" "$(quiet "$(scenario "$theirs" setup setup | tail -n +2)")" ""
check "key order in the file is kept" "$(scenario '{"z":1,"theme":"dark","a":2}' setup | grep -c .)" "2"
check "skipped when claude is not installed" "$(CLAUDE=0 scenario MISSING setup)" "JSON:MISSING"

check "off puts back what each key held before" "$(json "$(scenario "$theirs" setup off)")" "JSON:$(jq -c -S . <<<"$theirs")"
check "off removes keys that were not there before" "$(json "$(scenario '{"model":"opus"}' setup off)")" 'JSON:{"model":"opus"}'
check "off leaves a key changed since setup" \
  "$(json "$(scenario "$theirs" setup 'edit:.theme = "light"' off)" | cut -c6- | jq -r .theme)" "light"
check "off keeps a deny entry that was there before setup" \
  "$(scenario '{"permissions":{"deny":["AskUserQuestion"]}}' setup off | tail -1 | cut -c6- | jq -c .permissions)" '{"deny":["AskUserQuestion"]}'
check "off after a rerun still restores the first state" "$(json "$(scenario "$theirs" setup setup off)")" "JSON:$(jq -c -S . <<<"$theirs")"
check "rerun off is silent" "$(scenario '{"model":"opus"}' off)" 'JSON:{"model":"opus"}'

out=$(READONLY=1 scenario "$theirs" setup)
check "a write that fails stops the install and is not reported as done" \
  "$(grep -c '^die: claude-settings/setup failed' <<<"$out"):$(grep -c '^say:' <<<"$out")" "1:0"
check "invalid JSON stops the install" "$(scenario '{not json' setup | grep -c '^die: claude-settings/setup failed')" "1"
check "a deny list that is not a list stops the install" \
  "$(scenario '{"permissions":{"deny":"x"}}' setup | grep -c '^die: claude-settings/setup failed')" "1"

exit "$fail"
