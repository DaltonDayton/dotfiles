#!/usr/bin/env bash
# What features/nvim/.../lua/config/theme.lua hands to lazy for a staged Omarchy
# theme, and what lua/plugins/colorscheme.lua makes of it. Each case stages a
# neovim.lua in a throwaway HOME and reads the result back as JSON; no plugin is
# installed or loaded.
set -uo pipefail
nvim_dir=$(cd "$(dirname "$0")/.." && pwd)/features/nvim/files/.config/nvim
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # <name> <command...>
  local name=$1; shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; fail=1; fi
}
is() { [ "$1" = "$2" ]; }

spec=$tmp/.local/state/omarchy/current/theme/neovim.lua
mkdir -p "$(dirname "$spec")"
cat > "$tmp/dump.lua" <<'L'
package.path = arg[1] .. "/lua/?.lua;" .. package.path
local function plain(v) -- functions don't encode
  if type(v) == "function" then return "<function>" end
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = plain(x) end
  return out
end
io.write(vim.json.encode(plain(require(arg[2])[arg[3]] and require(arg[2])[arg[3]]() or require(arg[2]))))
L
dump() { HOME=$tmp XDG_STATE_HOME=$tmp/state XDG_DATA_HOME=$tmp/data XDG_CACHE_HOME=$tmp/cache nvim --headless -u NONE -l "$tmp/dump.lua" "$nvim_dir" "$@" 2>&1; }
theme() { dump config.theme plugins; }   # the staged theme's plugin specs
q() { jq -r "$1" <<<"$out"; }

aether='["bjarneo/aether.nvim","v3","aether"]'

echo "== a theme written for aether's first palette (base16 keys, no branch)"
cat > "$spec" <<'L'
return {
  { "bjarneo/aether.nvim", name = "aether", opts = { colors = {
      base00 = "#000001", base01 = "#000002", base02 = "#000003", base03 = "#000004",
      base05 = "#000005", base08 = "#000008", base0D = "#00000d", base0E = "#00000e", base0F = "#00000f" } },
    config = function() end },
  { "LazyVim/LazyVim", opts = { colorscheme = "aether" } },
}
L
out=$(theme)
check "one plugin, LazyVim dropped"        is "$(q 'length')" 1
check "pinned to the installed aether"     is "$(q '.[0] | [.["1"], .branch, .name] | tojson')" "$aether"
check "base00 is the background"           is "$(q '.[0].opts.colors.bg')" "#000001"
check "and the darker backgrounds"         is "$(q '.[0].opts.colors | [.dark_bg, .darker_bg] | tojson')" '["#000001","#000001"]'
check "base01 lighter, base02 selection"   is "$(q '.[0].opts.colors | [.lighter_bg, .selection] | tojson')" '["#000002","#000003"]'
check "base03 muted, base05 foreground"    is "$(q '.[0].opts.colors | [.muted, .fg] | tojson')" '["#000004","#000005"]'
check "accents carried over"               is "$(q '.[0].opts.colors | [.red, .blue, .purple, .brown] | tojson')" '["#000008","#00000d","#00000e","#00000f"]'
check "the theme's own keys are kept"      is "$(q '.[0].opts.colors.base00')" "#000001"
sed -i 's/base02 = "#000003"/base02 = "#000001"/' "$spec"
out=$(theme)
check "a selection the background's color falls back to the lighter one" is "$(q '.[0].opts.colors.selection')" "#000002"

echo "== a theme written for aether v2 (bg_dark, comment, ...)"
cat > "$spec" <<'L'
return {
  { "bjarneo/aether.nvim", branch = "v2", name = "aether", opts = { colors = {
      bg = "#100000", bg_dark = "#200000", bg_highlight = "#300000", fg = "#400000",
      fg_dark = "#500000", comment = "#600000", magenta = "#700000" } } },
  { "LazyVim/LazyVim", opts = { colorscheme = "aether" } },
}
L
out=$(theme)
check "branch moved to the installed one"  is "$(q '.[0].branch')" v3
check "bg_dark is dark_bg, and darker"     is "$(q '.[0].opts.colors | [.dark_bg, .darker_bg] | tojson')" '["#200000","#200000"]'
check "bg_highlight lighter and selection" is "$(q '.[0].opts.colors | [.lighter_bg, .selection] | tojson')" '["#300000","#300000"]'
check "comment muted, fg_dark dark_fg"     is "$(q '.[0].opts.colors | [.muted, .dark_fg] | tojson')" '["#600000","#500000"]'
check "old names stay for the theme's callbacks" is "$(q '.[0].opts.colors | [.comment, .fg_dark] | tojson')" '["#600000","#500000"]'

echo "== a theme from Omarchy's template (fork url, v3 keys)"
cat > "$spec" <<'L'
return {
  { "omacom/aether.nvim", branch = "v3", name = "aether", opts = { colors = {
      bg = "#aa0000", dark_bg = "#bb0000", selection = "#cc0000", muted = "#dd0000" } } },
  { "LazyVim/LazyVim", opts = { colorscheme = "aether" } },
}
L
out=$(theme)
check "same single aether"                 is "$(q '.[0] | [.["1"], .branch, .name] | tojson')" "$aether"
check "its colors untouched"               is "$(q '.[0].opts.colors | to_entries | sort_by(.key) | from_entries | tojson')" '{"bg":"#aa0000","dark_bg":"#bb0000","muted":"#dd0000","selection":"#cc0000"}'
out=$(dump plugins.colorscheme)
check "catalogue holds aether once"        is "$(q '[.[] | select(.name == "aether")] | length')" 1
check "and it is the active, eager one"    is "$(q '.[] | select(.name == "aether") | .lazy')" false

echo "== a scheme that builds on aether (dependency)"
cat > "$spec" <<'L'
return {
  { "bjarneo/hackerman.nvim", dependencies = { "bjarneo/aether.nvim" }, priority = 1000 },
  { "LazyVim/LazyVim", opts = { colorscheme = "hackerman" } },
}
L
out=$(theme)
check "the dependency is the same aether"  is "$(q '.[0].dependencies[0] | [.["1"], .branch, .name] | tojson')" "$aether"

echo "== a theme with its own plugin"
cat > "$spec" <<'L'
return {
  { "folke/tokyonight.nvim", opts = { style = "night" } },
  { "LazyVim/LazyVim", opts = { colorscheme = "tokyonight" } },
}
L
out=$(theme)
check "passed through as written"          is "$(q '.[0] | [.["1"], .opts.style, .branch] | tojson')" '["folke/tokyonight.nvim","night",null]'

exit $fail
