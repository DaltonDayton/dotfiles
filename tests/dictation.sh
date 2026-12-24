#!/usr/bin/env bash
# Behavior of features/dictation/setup against a stubbed hex: it changes Hex
# only where Hex differs from the feature's files, and never removes a term or
# a spelling.
set -uo pipefail
feature=$(cd "$(dirname "$0")/.." && pwd)/features/dictation
fail=0
check() { # <name> <got> <want>
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fail=1; fi
}

# Runs setup against a Hex holding <settings json> and <vocabulary>; prints the
# changes it asked Hex for and whatever it said, one per line. Vocabulary is
# one "term" line per term plus one "term<TAB>spelling" line per spelling.
# <hex> is "running", "stopped" or "missing"; <installed> lists the model ids
# that are downloaded. HEX_CONFIG=absent starts without ~/.config/hex, and
# HEX_MODE sets the default mode Hex reports.
scenario() { # <hex> <settings> <vocabulary> [installed="parakeet_unified_en cohere_transcribe_2"]
  (
    T=$(mktemp -d); trap 'rm -r "$T"' EXIT
    state=$1; echo "$2" > "$T/settings"; printf '%s' "$3" > "$T/vocab"
    installed=" ${4-parakeet_unified_en cohere_transcribe_2} "
    HOME=$T/home
    if [[ ${HEX_CONFIG:-} != absent ]]; then
      mkdir -p "$HOME/.config/hex"; cp "$feature/hex.config.ts" "$HOME/.config/hex/"
    fi
    mode=${HEX_MODE-'{"transformations":["dotfiles"]}'}
    say() { echo "say: $*"; }
    run() { "$@"; }
    hex() {
      case "$1 ${2:-} ${3:-}" in
        "status "*) [[ $state == running ]] ;;
        "settings get dictation_processing.default_mode") jq -c '{settings: [{value: .}]}' <<<"$mode" ;;
        "settings set "*) echo "set $3 $4" ;;
        "commands init "*) echo "init"; mkdir -p "$HOME/.config/hex" ;;
        "settings get "*) jq -c --arg k "$3" '{settings: [{key: $k, value: .[$k]}]}' "$T/settings" ;;
        "settings apply "*)
          cat "$3" > "$T/applied"   # "-" reads stdin
          echo "apply $(jq -c 'keys' "$T/applied")"
          jq -s '.[0] * .[1]' "$T/settings" "$T/applied" > "$T/new" && mv "$T/new" "$T/settings" ;;
        "vocabulary list "*)
          jq -R -s '{entries: (split("\n") | map(select(. != "") | split("\t")) | group_by(.[0])
            | map({term: .[0][0]} + ((map(.[1]) | map(select(. != null))) as $s | if ($s | length) > 0 then {sounds_like: $s} else {} end)))}' "$T/vocab" ;;
        "vocabulary add "*)
          if [[ ${4:-} == --sounds-like ]]; then
            echo "add $3 <- $5"
            echo "$3" >> "$T/vocab"; tr ',' '\n' <<<"$5" | sed "s/^/$3\t/" >> "$T/vocab"
          else
            echo "add $3"; echo "$3" >> "$T/vocab"
          fi ;;
        "model list "*)
          jq -n --arg i "$installed" '{models: ["parakeet_ultra", "cohere_transcribe_2", "parakeet_unified_en"]
            | map(. as $id | {id: $id, installed: ($i | contains(" " + $id + " "))})}' ;;
        *) echo "unexpected: hex $*" ;;
      esac
    }
    if [[ $state == missing ]]; then unset -f hex; PATH=$T; fi
    FEATURE=$feature
    eval "$(<"$feature/setup")"
  ) 2>&1
}

want=$(jq -c . "$feature/settings.json")
# The feature's vocabulary file as Hex would hold it when in sync.
synced=$(awk -F': *' '{ print $1; n = split($2, s, / *, */); for (i = 1; i <= n; i++) if (s[i] != "") print $1 "\t" s[i] }' "$feature/vocabulary")$'\n'
stock='{"model_switch_other": null, "labs.model_switch_shortcut": false, "labs.parakeet_ultra": false, "transcription.model": "parakeet_ultra", "transcription.language": "en"}'
changes() { grep -c -e '^apply ' -e '^add ' <<<"$1"; }

check "in sync: nothing to do" "$(scenario running "$want" "$synced")" ""

out=$(scenario running "$stock" "")
check "stock Hex: settings applied once, every term added" \
  "$(grep -c '^apply ' <<<"$out"):$(grep -c '^add ' <<<"$out")" "1:$(grep -c . "$feature/vocabulary")"

check "a missing term is added with its spellings" \
  "$(scenario running "$want" "$(grep -v '^Catppuccin' <<<"$synced")"$'\n')" \
  "add Catppuccin <- Capuchin,capuan"

check "a missing spelling is added alone, by-hand terms and spellings stay" \
  "$(scenario running "$want" "$(grep -v -P '^Catppuccin\tcapuan$' <<<"$synced")"$'\nMy Own Term\nOmarchy\tOh Marchy\n')" \
  "add Catppuccin <- capuan"

check "spellings compare without regard to case" \
  "$(scenario running "$want" "$(sed 's/\tCapuchin$/\tcapuchin/' <<<"$synced")"$'\n')" ""

check "key order in Hex's reply does not count as a difference" \
  "$(scenario running "$(jq -c 'to_entries | reverse | from_entries' "$feature/settings.json")" "$synced")" ""

swapped=$(jq -c '."transcription.model" as $m | ."transcription.language" as $l
  | ."transcription.model" = .model_switch_other.model | ."transcription.language" = .model_switch_other.language
  | .model_switch_other = {model: $m, language: $l}' "$feature/settings.json")
check "swapped to the other model with the swap key: left alone" "$(scenario running "$swapped" "$synced")" ""

out=$(scenario running "$stock" "$synced" "cohere_transcribe_2")
check "dictation model not downloaded: other settings applied, model left alone" \
  "$(grep '^apply ' <<<"$out")" 'apply ["labs.model_switch_shortcut","labs.parakeet_ultra","model_switch_other","paste_with_shift"]'
check "dictation model not downloaded: says how to fetch it" \
  "$(grep -c 'hex model install parakeet_unified_en' <<<"$out")" "1"

out=$(scenario running "$stock" "$synced" "parakeet_unified_en")
check "swap model not downloaded: says how to fetch it" \
  "$(grep -c 'hex model install cohere_transcribe_2' <<<"$out")" "1"

check "models missing but settings otherwise in sync: stays quiet" \
  "$(scenario running "$(jq -c '."transcription.model" = "parakeet_ultra"' <<<"$want")" "$synced" "")" ""

check "config missing: Hex's directory is made and the file copied" \
  "$(HEX_CONFIG=absent scenario running "$want" "$synced" | sed 's| /.*/home/| ~/|')" \
  "init"
check "default mode without the step: added after the steps already there" \
  "$(HEX_MODE='{"transformations":["mine"]}' scenario running "$want" "$synced")" \
  'set dictation_processing.default_mode {"transformations":["mine","dotfiles"]}'

out=$(scenario missing "$stock" "")
check "Hex not installed: one note, no changes" "$(grep -c '^say: note: ' <<<"$out"):$(changes "$out")" "1:0"

out=$(scenario stopped "$stock" "")
check "Hex not running: one note, no changes" "$(grep -c '^say: note: ' <<<"$out"):$(changes "$out")" "1:0"

exit $fail
