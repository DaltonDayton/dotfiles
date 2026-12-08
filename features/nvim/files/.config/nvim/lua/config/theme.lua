-- Omarchy owns the colorscheme.
--
-- `omarchy theme set <name>` re-stages ~/.local/state/omarchy/current/theme/,
-- and that directory's neovim.lua is a lazy.nvim spec for the theme: the
-- colorscheme plugin, plus a LazyVim entry carrying the colorscheme name.
-- Omarchy generates most of them from default/themed/neovim.lua.tpl as
-- aether.nvim with the theme's palette in `opts`; a handful of themes ship a
-- hand-written neovim.lua naming their own plugin instead.
--
-- Upstream symlinks that file to lua/plugins/theme.lua and lets lazy's change
-- detection notice the swap. Neither half of that works here:
--
--   * This config isn't LazyVim. Importing the spec as-is would have lazy
--     install LazyVim and, since the entry carries `opts` and no `config`,
--     call require("lazyvim").setup() -- a whole distro landing on top of this
--     one. The entry is read for its colorscheme name and then dropped.
--   * ~/.config/nvim is a symlink into a git repo, so upstream's relative
--     symlink would resolve against the repo rather than $HOME, and an
--     absolute one would commit a hardcoded /home/<user> path. The spec is
--     read from its real path instead, and a watcher on the staging directory
--     stands in for lazy's change detection.

local M = {}

local CURRENT = vim.fn.expand("~/.local/state/omarchy/current")
local SPEC = CURRENT .. "/theme/neovim.lua"

-- The colorscheme to fall back to when there is no staged Omarchy theme (a
-- non-Omarchy host, or a first boot before any theme is applied). Built in, so
-- it needs no plugin.
local FALLBACK = "habamax"

-- The one aether every theme runs on. Themes name it three ways (the original
-- repo's main and v2 branches, Omarchy's fork on v3), each with its own palette
-- keys, but only one copy can be installed: they all provide `require("aether")`.
M.AETHER = { "bjarneo/aether.nvim", branch = "v3", name = "aether" }

-- Older palette keys, as the v3 names that copy reads. A key the theme already
-- gave under its v3 name is left alone, so a v3 theme passes through untouched,
-- and the old keys stay: a theme's on_highlights callback may read them.
local OLDER_KEYS = {
  -- main: base16
  base00 = { "bg", "dark_bg", "darker_bg" },
  base01 = { "lighter_bg" },
  base02 = { "selection" },
  base03 = { "muted" },
  base04 = { "dark_fg" },
  base05 = { "fg" },
  base06 = { "light_fg" },
  base07 = { "bright_fg" },
  base08 = { "red" },
  base09 = { "orange" },
  base0A = { "yellow" },
  base0B = { "green" },
  base0C = { "cyan" },
  base0D = { "blue" },
  base0E = { "purple" },
  base0F = { "brown" },
  -- v2
  bg_dark = { "dark_bg", "darker_bg" },
  bg_dark1 = { "darker_bg" },
  bg_highlight = { "lighter_bg", "selection" },
  comment = { "muted" },
  fg_dark = { "dark_fg" },
  special_char = { "brown" },
}

local function is_aether(url)
  return type(url) == "string" and url:match("/aether%.nvim$") ~= nil
end

local function translate(colors)
  local given = vim.deepcopy(colors)
  -- Sorted, so where two old keys feed one name (bg_dark before bg_dark1) the
  -- result doesn't depend on table order.
  local old = vim.tbl_keys(OLDER_KEYS)
  table.sort(old)
  for _, key in ipairs(old) do
    for _, name in ipairs(OLDER_KEYS[key]) do
      if given[key] and given[name] == nil and colors[name] == nil then
        colors[name] = given[key]
      end
    end
  end
  -- Several base16 themes give the selection the background's own color; the
  -- older aether tinted it, v3 paints it as given, which hides the selection.
  if not given.selection and colors.selection and colors.bg
    and colors.selection:lower() == colors.bg:lower() and colors.lighter_bg then
    colors.selection = colors.lighter_bg
  end
end

-- Point an aether entry, or a scheme's dependency on it, at M.AETHER.
local function use_one_aether(entry)
  if is_aether(entry[1]) then
    entry[1], entry.branch, entry.name = M.AETHER[1], M.AETHER.branch, M.AETHER.name
    if type(entry.opts) == "table" and type(entry.opts.colors) == "table" then
      translate(entry.opts.colors)
    end
  end
  for i, dep in ipairs(type(entry.dependencies) == "table" and entry.dependencies or {}) do
    if is_aether(type(dep) == "table" and dep[1] or dep) then
      entry.dependencies[i] = vim.deepcopy(M.AETHER)
    end
  end
end

---Read the staged spec.
---@return table[]|nil plugins  colorscheme plugin specs, active one first
---@return string|nil scheme    colorscheme to activate
local function read_spec()
  local ok, spec = pcall(dofile, SPEC)
  if not ok or type(spec) ~= "table" then
    return nil, nil
  end

  local plugins, scheme = {}, nil
  for _, entry in ipairs(spec) do
    if type(entry) == "table" and type(entry[1]) == "string" then
      if entry[1] == "LazyVim/LazyVim" then
        scheme = (entry.opts and entry.opts.colorscheme) or scheme
      else
        use_one_aether(entry)
        table.insert(plugins, entry)
      end
    end
  end

  if not scheme or #plugins == 0 then
    return nil, nil
  end
  return plugins, scheme
end

-- lazy keys Config.plugins by the spec's `name`, falling back to the last
-- segment of the url -- so "folke/tokyonight.nvim" is "tokyonight.nvim", not
-- the full repo path.
local function plugin_key(plugin)
  return plugin.name or plugin[1]:match("[^/]+$")
end

-- Groups some colorschemes leave undefined; `default = true` yields to any
-- theme (or plugin) that does define them.
local function normalize()
  vim.api.nvim_set_hl(0, "GitSignsCurrentLineBlame", { link = "NonText", default = true })
end

local function activate(scheme)
  pcall(vim.cmd.colorscheme, scheme)
  require("config.transparency").apply()
  normalize()
end

---The active theme's plugin spec, for lua/plugins/colorscheme.lua.
---@return table[]
function M.plugins()
  local plugins = read_spec()
  if not plugins then
    return {}
  end

  local out = {}
  for _, plugin in ipairs(plugins) do
    plugin = vim.deepcopy(plugin)
    plugin.lazy = false -- the colorscheme has to be up before anything draws
    plugin.priority = 1000
    table.insert(out, plugin)
  end
  return out
end

---Apply the staged theme. lazy has already loaded the plugin by this point
---(lua/plugins/colorscheme.lua marks it lazy = false); this sets the scheme.
function M.apply()
  local plugins, scheme = read_spec()
  if not scheme then
    activate(FALLBACK)
    return
  end

  pcall(function()
    require("lazy").load({ plugins = { plugin_key(plugins[1]) } })
  end)
  activate(scheme)
end

---Swap to the newly staged theme without restarting.
function M.reload()
  local plugins, scheme = read_spec()
  if not scheme then
    return
  end

  local Config = require("lazy.core.config")
  local Loader = require("lazy.core.loader")
  local plugin = Config.plugins[plugin_key(plugins[1])]

  -- Clear first, so a group the outgoing theme defined and the incoming one
  -- doesn't can't survive the swap.
  vim.cmd("highlight clear")
  if vim.fn.exists("syntax_on") == 1 then
    vim.cmd("syntax reset")
  end
  -- A light theme sets this itself; reset so switching away from one restores.
  vim.o.background = "dark"

  if plugin then
    -- Two aether-based themes are the same plugin with a different palette, and
    -- lazy caches both the resolved opts and the plugin's own lua modules, so
    -- neither would pick up the new colours on their own. Hand the new opts over
    -- as a function, which discards the inherited value rather than merging the
    -- outgoing palette underneath it, then drop both caches.
    if plugins[1].opts then
      local opts = plugins[1].opts
      plugin.opts = function()
        return vim.deepcopy(opts)
      end
      plugin._.cache = nil
    end

    require("lazy.core.util").walkmods(plugin.dir .. "/lua", function(modname)
      package.loaded[modname] = nil
      package.preload[modname] = nil
    end)

    if plugin._.loaded then
      Loader.reload(plugin) -- re-runs config with the opts set above
    else
      Loader.colorscheme(scheme)
    end
  else
    Loader.colorscheme(scheme)
  end

  activate(scheme)
  vim.cmd("redraw!")
  vim.api.nvim_exec_autocmds("ColorScheme", { modeline = false })
end

---Watch for `omarchy theme set`.
---
---It stages into current/next-theme and finishes with `rm -rf current/theme &&
---mv next-theme theme`, so neovim.lua's inode is replaced wholesale -- an
---fs_event on the file itself would be left watching the deleted one. Watch
---current/, which survives, and debounce the burst of events one swap produces.
function M.watch()
  if not vim.uv.fs_stat(CURRENT) then
    return
  end

  local handle = vim.uv.new_fs_event()
  local timer = vim.uv.new_timer()
  if not handle or not timer then
    return
  end

  local ok = pcall(function()
    assert(handle:start(CURRENT, {}, function()
      timer:stop()
      timer:start(150, 0, vim.schedule_wrap(function()
        M.reload()
      end))
    end))
  end)

  if not ok then
    handle:close()
    timer:close()
  end
end

function M.setup()
  M.apply()
  M.watch()
end

return M
