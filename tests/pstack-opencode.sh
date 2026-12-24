#!/usr/bin/env bash
# Behavior of features/pstack/{setup,off}.d/opencode against a stubbed opencode
# and isolated XDG_CONFIG_HOME: adds plugin and instructions once, stays silent
# when already in sync, preserves unrelated config, and cleanly undoes on off.
set -uo pipefail
feature=$(cd "$(dirname "$0")/.." && pwd)/features/pstack
fail=0
check() { # <name> <got> <want>
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fail=1; fi
}

PLUGIN='github:michael-denyer/pstack-claude#main'

# Runs setup or off with stubbed opencode and isolated config file.
# Prints every stub call and `say:` line, then `JSON:<compact json>`.
scenario() { # <setup|off> <has_opencode:1|0> <plugins_list> <initial_json|MISSING>
  (
    T=$(mktemp -d); trap 'rm -r "$T"' EXIT
    export XDG_CONFIG_HOME="$T/cfg"
    mkdir -p "$XDG_CONFIG_HOME/opencode"
    cfg="$XDG_CONFIG_HOME/opencode/opencode.json"
    [[ $4 == MISSING ]] || printf '%s\n' "$4" > "$cfg"
    printf '%s\n' "$3" > "$T/plugins"

    say() { echo "say: $*"; }
    run() { echo "run: $*"; "$@"; }
    opencode() {
      case "$1 ${2:-}" in
        "plugin list") cat "$T/plugins" ;;
        "plugin add") printf '%s\n' "$3" >> "$T/plugins" ;;
        "plugin remove")
          grep -vxF -- "$3" "$T/plugins" > "$T/plugins.tmp" || true
          mv "$T/plugins.tmp" "$T/plugins" ;;
        *) echo "unexpected: opencode $*" ;;
      esac
    }
    if [[ $2 == 0 ]]; then
      unset -f opencode
      mkdir -p "$T/emptybin"
      for cmd in jq mktemp cat mv rm mkdir dirname grep; do
        p=$(command -v "$cmd") && ln -sf "$p" "$T/emptybin/$cmd"
      done
      PATH="$T/emptybin"
    fi

    FEATURE=$feature
    CHANGED=0
    script="$feature/$1.d/opencode"
    if [[ ! -f $script ]]; then echo "MISSING_SCRIPT"; exit 1; fi
    eval "$(<"$script")"
    if [[ -f $cfg ]]; then
      echo "JSON:$(jq -c -S . "$cfg")"
    else
      echo "JSON:MISSING"
    fi
  ) 2>&1
}

base_json='{"$schema":"https://opencode.ai/config.json","autoupdate":false}'
synced_json='{"$schema":"https://opencode.ai/config.json","autoupdate":false,"instructions":["~/.config/opencode/pstack-models.md"]}'
extra_json='{"$schema":"https://opencode.ai/config.json","autoupdate":false,"instructions":["~/custom.md"]}'
extra_synced='{"$schema":"https://opencode.ai/config.json","autoupdate":false,"instructions":["~/custom.md","~/.config/opencode/pstack-models.md"]}'

out=$(scenario setup 1 "No plugins found" "$base_json")
check "fresh setup adds plugin" "$(grep -c "^run: opencode plugin add $PLUGIN$" <<<"$out")" "1"
check "fresh setup updates json" "$(tail -1 <<<"$out")" "JSON:$synced_json"

out=$(scenario setup 1 "$PLUGIN" "$synced_json")
check "rerun setup is silent" "$(grep -v '^JSON:' <<<"$out")" ""
check "rerun setup keeps json" "$(tail -1 <<<"$out")" "JSON:$synced_json"

out=$(scenario setup 1 "$PLUGIN" "$extra_json")
check "setup preserves existing instructions" "$(tail -1 <<<"$out")" "JSON:$extra_synced"

legacy_json='{"$schema":"https://opencode.ai/config.json","autoupdate":false,"instructions":["~/.config/opencode/pstack-models.md","~/.config/opencode/omarchy.md"]}'
out=$(scenario setup 1 "$PLUGIN" "$legacy_json")
check "setup drops the retired omarchy.md entry" "$(tail -1 <<<"$out")" "JSON:$synced_json"
out=$(scenario off 1 "$PLUGIN" "$legacy_json")
check "off still drops a leftover omarchy.md entry" "$(tail -1 <<<"$out")" "JSON:$base_json"

out=$(scenario setup 1 "No plugins found" MISSING)
check "setup creates missing opencode.json" "$(tail -1 <<<"$out")" 'JSON:{"$schema":"https://opencode.ai/config.json","instructions":["~/.config/opencode/pstack-models.md"]}'

out=$(scenario setup 0 "" "$base_json")
check "setup skips cleanly when opencode missing" "$(grep -v '^JSON:' <<<"$out")" ""

out=$(scenario off 1 "$PLUGIN" "$synced_json")
check "off removes plugin" "$(grep -c "^run: opencode plugin remove $PLUGIN$" <<<"$out")" "1"
check "off drops empty instructions key" "$(tail -1 <<<"$out")" "JSON:$base_json"

out=$(scenario off 1 "$PLUGIN" "$extra_synced")
check "off preserves unrelated instructions" "$(tail -1 <<<"$out")" "JSON:$extra_json"

out=$(scenario off 1 "No plugins found" "$base_json")
check "rerun off is silent" "$(grep -v '^JSON:' <<<"$out")" ""

exit "$fail"
