# Sourced by tests/*.sh that run a feature's whole `setup` or `off`.

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fail=0
check() { # <name> <got> <want>
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fail=1; fi
}

# A PATH with only the plain tools feature scripts use. Inside it a harness
# (claude, opencode, omarchy, …) exists exactly when the test defines a
# function for it, and the real one on this machine cannot be reached.
sandbox_path() { # <dir>
  local cmd
  mkdir -p "$1"
  for cmd in bash jq grep sed awk cat rm mv cp ln mkdir mktemp dirname basename readlink cmp install sort cut tr head tail date touch find comm wc; do
    ln -sf "$(command -v "$cmd")" "$1/$cmd"
  done
  PATH=$1
}

# Runs features/<feature>/<setup|off> the way install.sh does: through
# run_script, under set -e, with the real helpers. The test defines `say` and
# `run` to record what happened; a failure prints `die: …` and ends the
# calling subshell.
feature_script() { # <feature> <setup|off> [changed=0]
  REPO=$repo
  die() { echo "die: $*"; exit 1; }
  source "$repo/lib/helpers.sh"
  run_script "$1" "$2" "${3:-0}"
}
