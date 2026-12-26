#!/usr/bin/env bash
# Apply a profile: for each feature it lists, install packages, link files, and
# run its setup; undo features that were dropped from the list. Safe to rerun,
# and silent when there's nothing to change.
#   ./install.sh                  apply the current profile (asks for one the first time)
#   ./install.sh --profile NAME   switch to profiles/NAME, then apply
#   ./install.sh --pick           pick the profile's features from a checklist, then apply
#
# Dropping a feature runs its `off`, removes its links (restoring any file they
# replaced), and removes the packages install.sh installed for it.
#
# How a run goes, top to bottom:
#   1. parse arguments, work out which profile applies, read its feature list
#   2. make sure Omarchy's hyprland.lua loads our ~/.config/hypr/features/*.lua
#   3. undo features that were applied last time but are no longer listed
#   4. for each listed feature: packages, links, then its `setup` script
#   5. reload Hyprland once if anything it reads changed
#
# Memory between runs lives in ~/.local/state/dotfiles/:
#   profile    the profile name chosen for this machine
#   applied    feature names applied so far (so step 3 knows what to undo)
#   links      "feature<TAB>path" for every symlink we own (so we only ever remove our own)
#              Both are added to as a run goes, so a run that fails part way still
#              remembers what it did, and dropping that feature later undoes it.
#   packages   "feature<TAB>package" for packages *we* installed (never ones that were already there)
#   install.log  every change, with a timestamp header per run
set -euo pipefail

REPO=$(cd "$(dirname "$0")" && pwd)             # absolute path of this repo, wherever it was cloned
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles
LOG=$STATE/install.log
mkdir -p "$STATE"
touch "$STATE/links" "$STATE/packages"           # the loops below read these even on a first run

# Everything that changes something goes through `say` or `run`, so stdout and
# the log file always agree. A run that changes nothing never calls either,
# which is what makes a no-op run silent.

# A file, not a variable: setup and off scripts call `say` from a subshell,
# where a variable set on the first call would be forgotten by the next script.
HEADER_DONE=$STATE/.header.$$
rm -f "$STATE"/.header.*
trap 'rm -f "$HEADER_DONE"' EXIT
say() { # print and log a change; the log gets a header once per run
  if [[ ! -e $HEADER_DONE ]]; then
    : > "$HEADER_DONE"
    printf '\n== %s  profile=%s\n' "$(date '+%F %T')" "$PROFILE" >> "$LOG"
  fi
  echo "$*"
  echo "$*" >> "$LOG"
}
run() { say "run: $*"; "$@"; }                   # announce a command, then execute it
die() { echo "error: $*" >&2; exit 1; }

source "$REPO/lib/helpers.sh"   # what setup and off scripts call, and run_script

# Precedence for the profile: --profile flag, then the remembered choice, then
# an interactive picker. The choice is written to state so later runs need
# no arguments at all.

PROFILE=""
[[ -r $STATE/profile ]] && PROFILE=$(<"$STATE/profile")
PICK=0
while (( $# )); do
  case $1 in
    --profile) PROFILE=${2:?--profile needs a name}; shift ;;
    --profile=*) PROFILE=${1#*=} ;;
    --pick) PICK=1 ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

if [[ -z $PROFILE ]]; then
  PROFILE=$(find "$REPO/profiles" -type f -printf '%f\n' | sort | gum choose --header "Profile for this machine")
fi
PROFILE_FILE=$REPO/profiles/$PROFILE
[[ -f $PROFILE_FILE ]] || die "no profile '$PROFILE' in profiles/"
[[ $(cat "$STATE/profile" 2>/dev/null) == "$PROFILE" ]] || { echo "$PROFILE" > "$STATE/profile"; say "profile set to $PROFILE"; }

# Commits in this clone run tests/run first (.githooks/pre-commit).
if [[ -d $REPO/.git && $(git -C "$REPO" config --local core.hooksPath) != .githooks ]]; then
  run git -C "$REPO" config --local core.hooksPath .githooks
fi

# Membership tests avoid `… | grep -q`: under pipefail it fails when grep exits
# on its match before the writer is done (the writer dies of SIGPIPE), which
# reads as "not in the list".
in_list() { # <item> <list...>
  local x
  for x in "${@:2}"; do [[ $x == "$1" ]] && return 0; done
  return 1
}
lists_path() { # <path>, stdin "feature<TAB>path" lines: is the path in column 2?
  p=$1 awk -F'\t' '$2 == ENVIRON["p"] { found = 1 } END { exit !found }'
}

# The profile file is one feature name per line; comments and blank lines are ignored.
listed() { { grep -v '^[[:space:]]*#' "$PROFILE_FILE" || true; } | awk NF | sort -u; }

# --pick: show every feature with its `about` line, preselect the ones in the
# profile, and rewrite the profile file from what was ticked. Only the first
# word of each chosen row (the feature name) is kept.
if (( PICK )); then
  mapfile -t current < <(listed)
  items=() selected=()
  for d in "$REPO"/features/*/; do
    n=$(basename "$d")
    items+=("$(printf '%-24s %s' "$n" "$(cat "$d/about" 2>/dev/null)")")
    in_list "$n" "${current[@]}" && selected+=("${items[-1]}")
  done
  chosen=$(IFS=,; gum choose --no-limit --height 40 --header "Features for $PROFILE (space to toggle)" \
    --selected="${selected[*]}" "${items[@]}") || die "cancelled"
  awk '{print $1}' <<<"$chosen" > "$PROFILE_FILE"
  say "profiles/$PROFILE now lists: $(listed | tr '\n' ' ')"
fi


# WANT is the feature list for this run. Validate it up front so a typo in a
# profile fails before anything has been changed.
mapfile -t WANT < <(listed)
for f in "${WANT[@]}"; do [[ -d $REPO/features/$f ]] || die "profiles/$PROFILE lists '$f', but features/$f doesn't exist"; done

# A feature can link things in two ways: `hypr.lua` always goes to
# ~/.config/hypr/features/<name>.lua, and anything under `files/` mirrors $HOME
# (files/.config/foo -> ~/.config/foo). Paths named in `linkdirs` are linked as
# one directory instead of file by file, for directories that other programs
# write into (nvim's data), so their writes land in the repo.
targets() { # <feature>: "src<TAB>dst" for everything it links
  local d=$REPO/features/$1 rel skip
  [[ -f $d/hypr.lua ]] && printf '%s\t%s\n' "$d/hypr.lua" "$HOME/.config/hypr/features/$1.lua"
  [[ -d $d/files ]] || return 0
  local -a dirs=()
  [[ -f $d/linkdirs ]] && mapfile -t dirs < "$d/linkdirs"
  for rel in "${dirs[@]}"; do printf '%s\t%s\n' "$d/files/$rel" "$HOME/$rel"; done
  while IFS= read -r rel; do
    skip=0
    for dir in "${dirs[@]}"; do [[ $rel == "$dir"/* ]] && skip=1; done   # inside a linkdir: covered by the dir link
    (( skip )) || printf '%s\t%s\n' "$d/files/$rel" "$HOME/$rel"
  done < <(find "$d/files" -type f -printf '%P\n' | sort)
}

# Two features linking the same path (e.g. both night lights) can't both be on.
# Build "feature<TAB>dst" for every enabled feature, sort by dst, and report
# any dst that appears twice in a row.
WANT_LINKS=$(for f in "${WANT[@]}"; do targets "$f" | cut -f2 | sed "s|^|$f\t|"; done)
dupes=$(sort -t$'\t' -k2 <<<"$WANT_LINKS" | awk -F'\t' '
  $2 != "" && $2 == prev { print "  " pf " and " $1 " both link " $2 } { prev = $2; pf = $1 }')
[[ -z $dupes ]] || die "conflicting features:"$'\n'"$dupes"

was_linked() { lists_path "$1" < "$STATE/links"; }   # did a previous run own this path?

is_linked() { [[ $(readlink -- "$2") == "$1" ]]; } # <src> <dst>

# Anything real that is in the way is moved aside, never deleted; `off`
# restores the newest such backup. That includes a working symlink someone
# else made. A link into this repo, or a dangling one, is just replaced.
link() { # <src> <dst>
  local src=$1 dst=$2
  mkdir -p "$(dirname "$dst")"
  if [[ -e $dst ]] && ! [[ -L $dst && $(readlink -- "$dst") == "$REPO/features/"* ]]; then
    local ts; ts=$(date +%s)
    if was_linked "$dst"; then
      # Something rewrote the file in place (sed -i does), which replaced our link.
      mv -- "$dst" "$dst.drift.$ts"
      say "warning: $dst had been replaced by a real file; kept it as $dst.drift.$ts"
      say "         compare: diff $src $dst.drift.$ts"
    else
      mv -- "$dst" "$dst.bak.$ts"
      say "backed up $dst -> $dst.bak.$ts"
    fi
  fi
  ln -sfn -- "$src" "$dst"   # -n: replace an existing symlink rather than linking inside it
  say "linked    $dst"
}

# The safety check here is the readlink: a path is only removed if it is a
# symlink that still points into this feature's directory. A real file, or a
# link something else made, is left alone.
unlink_and_restore() { # stdin: "feature<TAB>dst" lines
  local f dst bak
  while IFS=$'\t' read -r f dst; do
    [[ -L $dst && $(readlink -- "$dst") == "$REPO/features/$f/"* ]] || continue
    # A path an enabled feature links this run (a feature was renamed or its
    # files moved) is left for that feature to relink, and keeps its backup
    # for that feature's own `off`. Left in place, not removed: if the run
    # fails before the relink, the old link is still ours to undo next time.
    lists_path "$dst" <<<"$WANT_LINKS" && continue
    rm -- "$dst"
    [[ $dst == "$HOME/.config/hypr/"* ]] && HYPR_CHANGED=1
    bak=$(compgen -G "$dst.bak.*" | sort | tail -1 || true)
    if [[ -n $bak ]]; then mv -- "$bak" "$dst"; say "unlinked  $dst (restored $bak)"; else say "unlinked  $dst"; fi
  done
}
unlink_feature() { unlink_and_restore < <(awk -F'\t' -v f="$1" '$1 == f' "$STATE/links"); }

needed_by() { # <package>: an enabled feature that lists it, if any
  local g
  for g in "${WANT[@]}"; do
    grep -qxF -- "$1" "$REPO/features/$g/packages" "$REPO/features/$g/aur" 2>/dev/null && { echo "$g"; return 0; }
  done
  return 0
}

# Only packages recorded in $STATE/packages under this feature are candidates:
# that file is written when *we* install something, so a package that was
# already on the machine is never removed. Packages another enabled feature
# still lists are handed over to it instead of dropped.
drop_packages() { # <feature>: remove the packages install.sh installed for it
  local f=$1 p owner tmp drop=()
  mapfile -t mine < <(awk -F'\t' -v f="$f" '$1 == f { print $2 }' "$STATE/packages" | sort -u)
  (( ${#mine[@]} )) || return 0
  tmp=$(mktemp)
  awk -F'\t' -v f="$f" '$1 != f' "$STATE/packages" > "$tmp"
  for p in "${mine[@]}"; do
    owner=$(needed_by "$p")
    if [[ -n $owner ]]; then
      printf '%s\t%s\n' "$owner" "$p" >> "$tmp"
      say "kept $p (still needed by $owner)"
    else
      drop+=("$p")
      # makepkg's default OPTIONS include debug, so AUR builds bring a -debug package along.
      if pacman -Q "$p-debug" &>/dev/null; then drop+=("$p-debug"); fi
    fi
  done
  mv "$tmp" "$STATE/packages"
  (( ${#drop[@]} )) || return 0
  run omarchy pkg drop "${drop[@]}" && return 0
  say "warning: could not remove ${drop[*]} (something else may depend on them)"
  for p in "${drop[@]}"; do   # keep tracking whatever is still installed
    pacman -Q "$p" &>/dev/null && printf '%s\t%s\n' "$f" "$p" >> "$STATE/packages"
  done
  return 0
}

# `applied` and `links` are kept up to date as the run goes, not only at the
# end, so a feature a failed run got part way through can still be undone.
mark_applied() { grep -qxF -- "$1" "$STATE/applied" 2>/dev/null || echo "$1" >> "$STATE/applied"; }
unmark_applied() {
  local tmp; tmp=$(mktemp)
  grep -vxF -- "$1" "$STATE/applied" > "$tmp" || true
  mv "$tmp" "$STATE/applied"
}
own_link() { # <feature> <dst>
  grep -qxF -- "$1"$'\t'"$2" "$STATE/links" || printf '%s\t%s\n' "$1" "$2" >> "$STATE/links"
}

HYPR_CHANGED=0   # set whenever a file Hyprland reads is linked, unlinked or edited

# 2. Hyprland loader: one line appended to Omarchy's hyprland.lua. Not
#    require_all, because it skips symlinks and every feature file is one.
#    The line is Lua: at Hyprland startup it lists ~/.config/hypr/features/*.lua
#    (following symlinks) and requires each, so adding a feature never means
#    editing hyprland.lua again. The "-- dotfiles" tag marks it as ours.
LOADER='for f in io.popen("find -L \"$HOME/.config/hypr/features\" -maxdepth 1 -name \"*.lua\" -printf \"%f\\n\" 2>/dev/null | sort"):lines() do require("hypr.features." .. f:gsub("%.lua$", "")) end -- dotfiles'
if [[ -f ~/.config/hypr/hyprland.lua ]] && ! grep -qxF -- "$LOADER" ~/.config/hypr/hyprland.lua; then
  ensure_line ~/.config/hypr/hyprland.lua "$LOADER"
  HYPR_CHANGED=1
fi

# 3. Features dropped from the profile.
#    Compare last run's `applied` list with WANT; anything missing gets its
#    `off` script, its links removed, and its packages dropped, in that order,
#    because `off` may still need the linked files in place.
APPLIED=()
[[ -r $STATE/applied ]] && mapfile -t APPLIED < "$STATE/applied"
for f in "${APPLIED[@]}"; do
  in_list "$f" "${WANT[@]}" && continue
  say "-- off: $f"
  run_script "$f" off 1
  [[ -f $REPO/features/$f/hypr.lua ]] && HYPR_CHANGED=1
  unlink_feature "$f"
  drop_packages "$f"
  unmark_applied "$f"
done

# 4. Features in the profile.
#    Per feature: install missing packages (recording which ones we added),
#    create or fix its links (noting whether anything changed), then run its
#    setup. NEW_LINKS collects every link this run owns and replaces the old
#    `links` state file at the end.
NEW_LINKS=$(mktemp)
for f in "${WANT[@]}"; do
  d=$REPO/features/$f
  mark_applied "$f"
  missing=()
  for list in packages aur; do
    [[ -f $d/$list ]] || continue
    want=()
    while read -r p; do [[ -n $p ]] && ! pacman -Q "$p" &>/dev/null && want+=("$p"); done < "$d/$list"
    (( ${#want[@]} )) || continue
    if [[ $list == aur ]]; then run omarchy pkg aur add "${want[@]}"; else run omarchy pkg add "${want[@]}"; fi
    # Only what install.sh installed gets removed again when the feature is dropped.
    printf "$f\t%s\n" "${want[@]}" >> "$STATE/packages"
  done

  changed=0
  while IFS=$'\t' read -r src dst; do
    printf '%s\t%s\n' "$f" "$dst" >> "$NEW_LINKS"
    if ! is_linked "$src" "$dst"; then
      link "$src" "$dst"
      own_link "$f" "$dst"   # after link(): it asks was_linked about earlier runs
      changed=1
      [[ $dst == "$HOME/.config/hypr/"* ]] && HYPR_CHANGED=1
    fi
  done < <(targets "$f")

  run_script "$f" setup "$changed"
done

# Links a still-enabled feature no longer ships (e.g. a deleted hypr.lua).
unlink_and_restore < <(sort "$STATE/links" | comm -23 - <(sort "$NEW_LINKS"))

# Remember this run for the next one.
printf '%s\n' "${WANT[@]}" | awk NF > "$STATE/applied"
mv "$NEW_LINKS" "$STATE/links"

# 5. Validate Hyprland once if anything it reads changed.
#    Only inside a running Hyprland session (the instance signature is set);
#    over SSH or in a TTY there is nothing to reload.
if (( HYPR_CHANGED )) && command -v hyprctl >/dev/null && [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  hyprctl reload >/dev/null
  errors=$(hyprctl configerrors)
  if [[ -n $errors && $errors != "no errors" ]]; then say "hyprland config errors:"; say "$errors"; else say "hyprland reloaded, no config errors"; fi
fi
