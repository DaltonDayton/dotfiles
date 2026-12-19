#!/usr/bin/env bash
# Behavior of features/dictation/setup against a stubbed hex: it changes Hex
# only where Hex differs from the feature's files, and never removes a term.
set -uo pipefail
feature=$(cd "$(dirname "$0")/.." && pwd)/features/dictation
fail=0
check() { # <name> <got> <want>
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fail=1; fi
}

# Runs setup against a Hex holding <settings json> and <vocabulary lines>;
# prints the changes it asked Hex for and whatever it said, one per line.
# <hex> is "running", "stopped" or "missing"; <model> is whether the swap
# model is installed.
scenario() { # <hex> <settings> <vocabulary> [model=true]
  (
    T=$(mktemp -d); trap 'rm -r "$T"' EXIT
    state=$1; echo "$2" > "$T/settings"; printf '%s' "$3" > "$T/vocab"; installed=${4:-true}
    say() { echo "say: $*"; }
    run() { "$@"; }
    hex() {
      case "$1 ${2:-}" in
        "status "*) [[ $state == running ]] ;;
        "settings get") jq -c --arg k "$3" '{settings: [{key: $k, value: .[$k]}]}' "$T/settings" ;;
        "settings apply") echo "apply"; jq -s '.[0] * .[1]' "$T/settings" "$3" > "$T/new" && mv "$T/new" "$T/settings" ;;
        "vocabulary list") jq -R -s '{entries: (split("\n") | map(select(. != "") | {term: .}))}' "$T/vocab" ;;
        "vocabulary add") echo "add $3"; echo "$3" >> "$T/vocab" ;;
        "model list") jq -n --argjson i "$installed" '{models: [{id: "cohere_transcribe_2", installed: $i}]}' ;;
        *) echo "unexpected: hex $*" ;;
      esac
    }
    if [[ $state == missing ]]; then unset -f hex; PATH=$T; fi
    FEATURE=$feature
    eval "$(<"$feature/setup")"
  ) 2>&1
}

want=$(jq -c . "$feature/settings.json")
terms=$(<"$feature/vocabulary")
stock='{"model_switch_other": null, "labs.model_switch_shortcut": false}'

check "in sync: nothing to do" "$(scenario running "$want" "$terms"$'\n')" ""

check "stock Hex: settings applied, every term added" \
  "$(scenario running "$stock" "" | grep -c -e '^apply$' -e '^add ')" \
  "$(( 1 + $(grep -c . "$feature/vocabulary") ))"

check "only missing terms are added, extra ones stay" \
  "$(scenario running "$want" "$(sed '$d' "$feature/vocabulary")"$'\nMy Own Term\n')" \
  "add $(tail -n1 "$feature/vocabulary")"

check "key order in Hex's reply does not count as a difference" \
  "$(scenario running "$(jq -c 'to_entries | reverse | from_entries' "$feature/settings.json")" "$terms"$'\n')" ""

out=$(scenario running "$stock" "$terms"$'\n' false)
check "swap model missing: says how to fetch it, once settings are applied" \
  "$(grep -c 'hex model install cohere_transcribe_2' <<<"$out")" "1"

check "swap model missing but settings in sync: stays quiet" \
  "$(scenario running "$want" "$terms"$'\n' false)" ""

out=$(scenario missing "$stock" "")
check "Hex not installed: one note, no changes" \
  "$(grep -c '^say: note: ' <<<"$out"):$(grep -c -e '^apply$' -e '^add ' <<<"$out")" "1:0"

out=$(scenario stopped "$stock" "")
check "Hex not running: one note, no changes" \
  "$(grep -c '^say: note: ' <<<"$out"):$(grep -c -e '^apply$' -e '^add ' <<<"$out")" "1:0"

exit $fail
