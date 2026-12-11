#!/usr/bin/env bash
# Behavior of features/battlenet-tsm/hypr.lua under plain Lua, against a stubbed
# `hl` and `o`: fake monitors and windows, a fake clock for hl.timer, and
# dispatches that are recorded and applied. No Hyprland is touched.
set -uo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
exec lua - "$src/features/battlenet-tsm/hypr.lua" <<'LUA'
local feature = arg[1]
local fail = 0
local function check(name, cond)
  print((cond and "ok   " or "FAIL ") .. name)
  if not cond then fail = 1 end
end

local DP2 = { name = "DP-2", x = 0, y = 0, width = 3440, scale = 1 }
local DP3 = { name = "DP-3", x = 0, y = 1440, width = 3440, scale = 1 }

-- A fresh Hyprland per scenario. `monitors` is what is connected while the
-- feature loads; Omarchy numbers a monitor's workspaces from its place in it.
local function world(monitors, already)
  local handlers, timers, now, windows = {}, {}, 0, {}
  local h = { monitors = monitors, rules = {}, log = {}, already = already }
  for _, w in ipairs(already or {}) do windows["address:" .. w.address] = w end
  local function block(monitor)
    for i, m in ipairs(h.monitors) do
      if m.name == monitor.name then return i - 1 end
    end
    return 0
  end
  o = {
    window = function(match, rule) h.rules[#h.rules + 1] = { match = match, rule = rule } end,
    workspaces = { workspace_id = function(monitor, slot) return block(monitor) * 10 + slot end },
  }
  h.follows = {}
  hl = {
    on = function(ev, fn) handlers[#handlers + 1] = { ev = ev, fn = fn } end,
    timer = function(fn, opts) timers[#timers + 1] = { fn = fn, at = now + opts.timeout } end,
    get_monitors = function() return h.monitors end,
    get_windows = function() return h.already or {} end,
    dsp = { window = {
      move = function(a) return { op = "move", a = a } end,
      resize = function(a) return { op = "resize", a = a } end,
      float = function(a) return { op = "float", a = a } end,
      fullscreen = function(a) return { op = "fullscreen", a = a } end,
    } },
    dispatch = function(d)
      local w = windows[d.a.window]
      h.log[#h.log + 1] = d.op .. (d.a.workspace and " workspace " .. d.a.workspace or "")
      if d.op == "move" and d.a.workspace then
        h.follows[#h.follows + 1] = d.a.follow ~= false
        w.workspace = tonumber(d.a.workspace)
        for _, m in ipairs(h.monitors) do
          if block(m) == (w.workspace - 1) // 10 then w.monitor = m end
        end
      elseif d.op == "move" then w.at = { x = d.a.x, y = d.a.y }
      elseif d.op == "fullscreen" then w.fullscreen = d.a.action == "set" and 2 or 0 end
    end,
  }
  dofile(feature)
  function h.open(w)
    windows["address:" .. w.address] = w
    for _, handler in ipairs(handlers) do
      if handler.ev == "window.open" then handler.fn(w) end
    end
  end
  local function fire(ev, w)
    for _, handler in ipairs(handlers) do
      if handler.ev == ev then handler.fn(w) end
    end
  end
  function h.destroy(w) fire("window.destroy", w) end
  function h.focus(w) fire("window.active", w) end
  function h.pending() return #timers end
  function h.advance(ms)
    local till = now + ms
    while true do
      table.sort(timers, function(a, b) return a.at < b.at end)
      local t = timers[1]
      if not t or t.at > till then break end
      table.remove(timers, 1)
      now = t.at
      t.fn()
    end
    now = till
  end
  return h
end

local function wow(monitor, workspace, x, y)
  return { address = "0xw", class = "steam_app_battlenet", title = "World of Warcraft", mapped = true,
    monitor = monitor, workspace = workspace, at = { x = x, y = y }, fullscreen = 0 }
end

-- At login the feature loads before the bottom monitor is connected.
do
  local h = world({ DP2 })
  h.monitors = { DP2, DP3 }
  local w = wow(DP3, 11, 0, 1440)
  h.open(w)
  check("WoW goes to slot 6 of the bottom monitor as connected when it opens", w.workspace == 16)
  w.workspace = 12
  h.advance(30000)
  check("moved by hand afterwards, it is left there", w.workspace == 12)
end

-- A display change makes Wine hide the window and show it again.
do
  local h = world({ DP2, DP3 })
  local w = wow(DP3, 11, 0, 1440)
  h.open(w)
  check("a launch takes you to the game", h.follows[1] == true)
  h.advance(40000); w.workspace = 11
  h.open(w)
  check("shown again, it goes back to its workspace", w.workspace == 16)
  check("without taking you there", h.follows[2] == false)
  h.advance(40000); h.destroy(w)
  h.open(w)
  check("a new window at the same address counts as a launch", h.follows[3] == true)
end

-- A config reload starts the feature afresh with the game already running.
do
  local w = wow(DP3, 16, 0, 1440)
  local h = world({ DP2, DP3 }, { w })
  w.workspace = 11
  h.open(w)
  check("shown again after a reload, it still does not take you there", w.workspace == 16 and h.follows[1] == false)
end

do
  local w = wow(DP3, 12, 0, 1440)
  local h = world({ DP2, DP3 }, { w })
  w.at = { x = -3440, y = 1462 }
  h.advance(1000)
  check("already open at a reload, it is kept on-screen", w.at.x == 0 and w.at.y == 1440)
  check("and left on the workspace it was on", w.workspace == 12 and w.fullscreen == 0)
end

do
  local h = world({ DP2, DP3 })
  local w = wow(DP3, 11, 0, 1440)
  w.title = ""
  h.open(w)
  check("an untitled window is not sent anywhere", w.workspace == 11)
  w.title = "World of Warcraft"
  h.advance(1000)
  check("it goes once its title arrives", w.workspace == 16)
end

do
  local h = world({ DP2, DP3 })
  local w = wow(DP3, 16, 0, 1440)
  h.open(w)
  w.at = { x = -3440, y = 1462 }
  h.advance(1000)
  check("WoW off the left edge comes back to its monitor", w.at.x == 0 and w.at.y == 1440)
end

-- WoW asks X11 for (0,0) when it regains focus as a plain window, which lands it
-- a monitor-width left. Hyprland ignores such requests for a fullscreen window.
do
  local h = world({ DP2, DP3 })
  local w = wow(DP3, 11, 0, 1462)
  h.open(w)
  check("WoW is made fullscreen as it opens", w.fullscreen == 2)
  h.advance(52000)
  w.fullscreen = 0; w.at = { x = -3440, y = 1462 }
  h.focus(w)
  check("off the left edge as it regains focus, it comes straight back", w.at.x == 0 and w.at.y == 1440)
  w.at = { x = -3440, y = 1462 }
  h.advance(1000)
  check("and is still watched long after opening", w.at.x == 0 and w.at.y == 1440)
  w.fullscreen = 0
  h.open(w)
  check("shown again, it is made fullscreen again", w.fullscreen == 2)
  h.advance(5000)
  check("with a single watch running", h.pending() == 1)
  h.destroy(w)
  h.advance(5000)
  check("the watch ends when the window closes", h.pending() == 0)
end

-- The launcher and TSM open wherever you happen to be when their windows appear,
-- which can be minutes after the click.
do
  local h = world({ DP2 })
  h.monitors = { DP2, DP3 }
  local t = { address = "0xt", class = "steam_app_tsm", title = "TSM - Wine Desktop", mapped = true,
    monitor = DP2, workspace = 1, at = { x = 2308, y = 40 } }
  h.open(t)
  check("TSM goes to slot 4 of the bottom monitor", t.workspace == 14)
  check("without taking you there", h.follows[1] == false)
  t.workspace = 12
  h.advance(30000)
  check("moved by hand afterwards, it is left there", t.workspace == 12)
end

do
  local h = world({ DP2, DP3 })
  local b = { address = "0xb", class = "steam_app_battlenet", title = "", mapped = true,
    monitor = DP3, workspace = 11, at = { x = 1916, y = 2014 } }
  h.open(b)
  check("an untitled launcher window is not sent anywhere", b.workspace == 11)
  b.title = "Battle.net"
  h.advance(1000)
  check("the launcher goes to slot 4 of the bottom monitor once titled", b.workspace == 14)
  check("without taking you there", h.follows[1] == false)
  b.workspace = 12
  h.advance(30000)
  check("moved by hand afterwards, it is left there", b.workspace == 12)
  b.workspace = 14
  check("and is not made fullscreen", b.fullscreen == nil)
  h.advance(5000)
  check("and is no longer watched", h.pending() == 0)
end

os.exit(fail)
LUA
