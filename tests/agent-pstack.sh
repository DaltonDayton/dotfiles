#!/usr/bin/env bash
# Behavior of features/{claude,agy}-pstack/{setup,off} against stubbed claude,
# agy and npx: installs once, stays silent when already installed or when the
# harness is missing, and cleanly undoes on off.
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
fail=0
check() { # <name> <got> <want>
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fail=1; fi
}

# Runs one script with stubbed harnesses. Prints every `run:` and `say:` line.
scenario() { # <feature> <setup|off> <has_harness:1|0> <installed:1|0> [has_npx:1|0]
  (
    T=$(mktemp -d); trap 'rm -r "$T"' EXIT
    echo "$4" > "$T/plugin"; echo "$4" > "$T/market"
    say() { echo "say: $*"; }
    run() { echo "run: $*"; "$@"; }
    claude() {
      case "$*" in
        "plugin list") [[ $(<"$T/plugin") == 1 ]] && echo "  ❯ pstack@pstack-claude" ;;
        "plugin marketplace list") [[ $(<"$T/market") == 1 ]] && echo "  ❯ pstack-claude" ;;
        "plugin marketplace add michael-denyer/pstack-claude") echo 1 > "$T/market" ;;
        "plugin install pstack@pstack-claude") echo 1 > "$T/plugin" ;;
        "plugin uninstall pstack@pstack-claude") echo 0 > "$T/plugin" ;;
        "plugin marketplace remove pstack-claude") echo 0 > "$T/market" ;;
        *) echo "unexpected: claude $*" ;;
      esac
    }
    agy() {
      case "$*" in
        "plugin list") [[ $(<"$T/plugin") == 1 ]] && echo "- pstack (enabled, 1.0.0)" ;;
        "plugin uninstall pstack") echo 0 > "$T/plugin" ;;
        *) echo "unexpected: agy $*" ;;
      esac
    }
    npx() {
      case "$*" in
        "-y open-pstack --only agy --yes") echo 1 > "$T/plugin" ;;
        *) echo "unexpected: npx $*" ;;
      esac
    }
    [[ $3 == 1 ]] || unset -f claude agy
    [[ ${5:-1} == 1 ]] || unset -f npx
    if [[ $3 == 0 || ${5:-1} == 0 ]]; then
      mkdir -p "$T/emptybin"
      for cmd in grep rm; do ln -sf "$(command -v "$cmd")" "$T/emptybin/$cmd"; done
      PATH="$T/emptybin"
    fi
    FEATURE=$repo/features/$1
    CHANGED=0
    eval "$(<"$FEATURE/$2")"
  ) 2>&1
}

check "claude: fresh setup adds marketplace then plugin" "$(scenario claude-pstack setup 1 0)" \
  $'run: claude plugin marketplace add michael-denyer/pstack-claude\nrun: claude plugin install pstack@pstack-claude'
check "claude: rerun setup is silent" "$(scenario claude-pstack setup 1 1)" ""
check "claude: setup skips when claude is missing" "$(scenario claude-pstack setup 0 0)" ""
check "claude: off removes plugin then marketplace" "$(scenario claude-pstack off 1 1)" \
  $'run: claude plugin uninstall pstack@pstack-claude\nrun: claude plugin marketplace remove pstack-claude'
check "claude: rerun off is silent" "$(scenario claude-pstack off 1 0)" ""

check "agy: fresh setup installs through open-pstack" "$(scenario agy-pstack setup 1 0)" \
  "run: npx -y open-pstack --only agy --yes"
check "agy: rerun setup is silent" "$(scenario agy-pstack setup 1 1)" ""
check "agy: setup skips when agy is missing" "$(scenario agy-pstack setup 0 0)" ""
check "agy: setup explains a missing npx" "$(scenario agy-pstack setup 1 0 0)" \
  "say: note: npx is missing, so pstack was not installed for agy. Install node, then rerun"
check "agy: off uninstalls the plugin" "$(scenario agy-pstack off 1 1)" "run: agy plugin uninstall pstack"
check "agy: rerun off is silent" "$(scenario agy-pstack off 1 0)" ""

exit "$fail"
