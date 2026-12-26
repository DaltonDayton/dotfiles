#!/usr/bin/env bash
# Behavior of features/dev-envs/setup against stubbed mise and omarchy: which
# toolchains it installs, and that it takes back a Python an earlier run added.
set -uo pipefail
setup=$(cd "$(dirname "$0")/.." && pwd)/features/dev-envs/setup
fail=0
check() { # <name> <condition...>
  local name=$1; shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; fail=1; fi
}

# Runs setup with <installed toolchains> and <state file lines>; prints the
# omarchy calls it made, then "state:" and what is left in the state file.
scenario() { # <installed> <state>
  (
    STATE=$(mktemp -d); trap 'rm -r "$STATE"' EXIT
    installed=" $1 "
    [[ -n $2 ]] && printf '%s\n' $2 > "$STATE/dev-envs"
    source "$(dirname "$setup")/../../lib/helpers.sh"   # the real has_line; the rest is stubbed below
    say() { :; }
    run() { "$@"; }
    remove_line() { sed -i "/^$2\$/d" "$1"; }
    mise() { [[ $installed == *" ${*: -1} "* ]] && echo "${*: -1}"; }
    omarchy() {
      echo "omarchy $*"
      [[ $1 == install ]] && installed+="$3 " || installed=${installed/ $3 / }
    }
    eval "$(<"$setup")"
    echo "state: $(sort "$STATE/dev-envs" 2>/dev/null | xargs)"
  )
}

out=$(scenario "" "")
check "fresh machine installs go, dotnet, node" \
  bash -c '[[ $0 == *"install dev-env go"*"install dev-env dotnet"*"install dev-env node"* ]]' "$out"
check "fresh machine does not install python" bash -c '[[ $0 != *python* ]]' "$out"
check "installed toolchains are recorded" bash -c '[[ $0 == *"state: dotnet go node" ]]' "$out"

out=$(scenario "go dotnet node python" "go python")
check "a python setup installed is removed" bash -c '[[ $0 == *"omarchy remove dev-env python"* ]]' "$out"
check "its state line goes, the rest stay" bash -c '[[ $0 == *"state: go" ]]' "$out"

out=$(scenario "go dotnet node python" "go")
check "a python setup did not install is left alone" bash -c '[[ $0 != *omarchy* ]]' "$out"

out=$(scenario "go dotnet node" "go")
check "rerun with everything in place does nothing" bash -c '[[ $0 == "state: go" ]]' "$out"
exit $fail
