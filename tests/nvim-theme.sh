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

aether='["omacom/aether.nvim","v3","aether"]'

echo "== a theme naming the original repo, on another branch"
cat > "$spec" <<'L'
return {
  { "bjarneo/aether.nvim", branch = "v2", name = "aether", opts = { colors = { bg = "#100000" } },
    config = function() end },
  { "LazyVim/LazyVim", opts = { colorscheme = "aether" } },
}
L
out=$(theme)
check "one plugin, LazyVim dropped"        is "$(q 'length')" 1
check "pointed at the installed aether"    is "$(q '.[0] | [.["1"], .branch, .name] | tojson')" "$aether"
check "its options are left alone"         is "$(q '.[0].opts.colors | tojson')" '{"bg":"#100000"}'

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
sed -i 's/selection = "#cc0000"/selection_foreground = "#FFFFFF", selection_background = "#ffffff"/' "$spec"
out=$(theme)
check "selection text the color of its background becomes the theme background" \
  is "$(q '.[0].opts.colors | [.selection_foreground, .selection_background] | tojson')" '["#aa0000","#ffffff"]'
sed -i 's/selection_foreground = "#FFFFFF"/selection_foreground = "#123456"/' "$spec"
out=$(theme)
check "readable selection colors are left alone" is "$(q '.[0].opts.colors.selection_foreground')" "#123456"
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

echo "== a colorscheme applied by something other than the loader"
# aether's own hot reload re-applies the scheme a moment after a theme switch.
cat > "$tmp/solid.lua" <<'L'
package.path = arg[1] .. "/lua/?.lua;" .. package.path
require("config.theme").setup()
vim.cmd.colorscheme("habamax")
io.write(vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg and "solid" or "transparent")
L
out=$(HOME=$tmp XDG_STATE_HOME=$tmp/state XDG_DATA_HOME=$tmp/data XDG_CACHE_HOME=$tmp/cache nvim --headless -u NONE -l "$tmp/solid.lua" "$nvim_dir" 2>&1)
check "the background stays transparent"   is "$out" transparent

exit $fail
