#!/usr/bin/env bash
# Behavior of features/restore-after-reconnect/hypr.lua under plain Lua, against a
# stubbed `hl`: fake windows, a fake clock for hl.timer, and dispatches that are
# recorded and applied to the fake windows. No Hyprland is touched.
set -uo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
exec lua - "$src/features/restore-after-reconnect/hypr.lua" <<'LUA'
local feature = arg[1]
local fail = 0
local function check(name, cond)
  print((cond and "ok   " or "FAIL ") .. name)
  if not cond then fail = 1 end
end

local DP2, DP3 = { name = "DP-2" }, { name = "DP-3" }
local function win(address, class, title, monitor, ws, floating, x, y, w, h)
  return {
    address = address, class = class, title = title, mapped = true, fullscreen = 0,
    monitor = monitor, workspace = { id = ws, special = false }, floating = floating,
    at = { x = x, y = y }, size = { x = w, y = h },
  }
end

-- A fresh Hyprland per scenario: load the feature, let it sample the windows as
-- they stand, hand back the controls.
local function world(windows)
  local handlers, timers, now, log = {}, {}, 0, {}
  -- Which monitor a workspace is on (11 and up belong to DP-3 unless moved), and
  -- which workspace each monitor shows.
  local h = { log = log, on = {}, view = { ["DP-2"] = 1, ["DP-3"] = 11 }, focused = nil }
  local function monitor_of(id) return h.on[id] or (id > 10 and "DP-3" or "DP-2") end
  local function monitor(name)
    return {
      name = name,
      active_workspace = { id = h.view[name] },
      set_workspace = function(_, id)
        log[#log + 1] = "view " .. name .. " " .. id
        h.view[name] = tonumber(id)
      end,
    }
  end
  local function target(a)
    for _, w in ipairs(windows) do
      if "address:" .. w.address == a.window then return w end
    end
  end
  hl = {
    on = function(ev, fn) handlers[ev] = fn end,
    timer = function(fn, opts) timers[#timers + 1] = { fn = fn, at = now + opts.timeout } end,
    get_windows = function() return windows end,
    get_active_window = function() return h.focused end,
    get_monitors = function() return { monitor("DP-2"), monitor("DP-3") } end,
    get_monitor = monitor,
    get_workspace = function(id) return { id = id, monitor = { name = monitor_of(id) } } end,
    dsp = { window = {
      move = function(a) return { op = "move", a = a } end,
      resize = function(a) return { op = "resize", a = a } end,
      float = function(a) return { op = "float", a = a } end,
    }, workspace = {
      move = function(a) return { op = "home", a = a } end,
    }, focus = function(a) return { op = "focus", a = a } end },
    dispatch = function(d)
      if d.op == "home" then
        log[#log + 1] = "home " .. d.a.workspace .. " " .. d.a.monitor
        h.on[tonumber(d.a.workspace)] = d.a.monitor
        return
      elseif d.op == "focus" then
        log[#log + 1] = "focus " .. d.a.window
        return
      end
      local w = target(d.a)
      log[#log + 1] = d.op .. " " .. d.a.window
      if d.op == "float" then w.floating = d.a.action == "on"
      elseif d.op == "resize" then w.size = { x = d.a.x, y = d.a.y }
      elseif d.a.workspace then w.workspace = { id = tonumber(d.a.workspace), special = false }
      else w.at = { x = d.a.x, y = d.a.y } end
    end,
  }
  dofile(feature)
  h.remove = function(m) handlers["monitor.removed"](m) end
  h.add = function(m) handlers["monitor.added"](m) end
  function h.advance(ms)
    local till = now + ms
    while true do
      table.sort(timers, function(a, b) return a.at < b.at end)
      if not timers[1] or timers[1].at > till then break end
      now = timers[1].at
      table.remove(timers, 1).fn()
    end
    now = till
  end
  h.advance(6000)
  return h
end
local function touched(log, address)
  for _, line in ipairs(log) do
    if line:find(address, 1, true) then return true end
  end
  return false
end
-- What the fold onto the other monitor does to a window.
local function fold(w, ws)
  w.monitor, w.workspace = DP2, { id = ws, special = false }
  w.at = { x = w.at.x, y = w.at.y - 1440 }
end
local function back(w)
  w.monitor = DP3
end

-- --- a floating window that is folded away, resized and drifts ----------------
do
  local tsm = win("0x1", "steam_app_tsm", "TSM - Wine Desktop", DP3, 14, true, 2308, 1480, 1129, 530)
  local firefox = win("0x2", "firefox", "Home", DP2, 1, false, 12, 38, 576, 1390)
  local h = world({ tsm, firefox })
  fold(tsm, 3); tsm.size = { x = 3440, y = 1440 }
  h.remove(DP3)
  h.advance(12000) -- sampling must not pick up the folded state meanwhile
  back(tsm); tsm.workspace.id = 14; tsm.at = { x = 2307, y = 1479 }
  h.add(DP3); h.advance(1000)
  check("float: position restored", tsm.at.x == 2308 and tsm.at.y == 1480)
  check("float: size restored", tsm.size.x == 1129 and tsm.size.y == 530)
  check("float: workspace kept", tsm.workspace.id == 14)
  check("other monitor's window untouched", not touched(h.log, "0x2"))
  local before = #h.log
  h.advance(5000)
  check("second pass is quiet when nothing moved", #h.log == before)
  tsm.at = { x = 2000, y = 1600 }
  h.advance(6000); fold(tsm, 3); h.remove(DP3); h.advance(1500)
  back(tsm); tsm.workspace.id = 14; tsm.at = { x = 1999, y = 1599 }
  h.add(DP3); h.advance(1000)
  check("a later drop restores where the window was moved since", tsm.at.x == 2000 and tsm.at.y == 1600)
end

-- --- a window still on the wrong workspace when the monitor is back -----------
do
  local term = win("0x1", "ghostty", "shell", DP3, 12, false, 46, 1478, 1667, 1390)
  local h = world({ term })
  fold(term, 2); h.remove(DP3); h.advance(1500)
  h.add(DP3); h.advance(1000)
  check("tiled: sent back to its workspace", term.workspace.id == 12)
  check("tiled: geometry left to the layout", #h.log == 1)
end

-- --- a window the app re-creates after the monitor returns --------------------
do
  local bnet = win("0x1", "steam_app_battlenet", "Battle.net", DP3, 14, true, 1916, 2014, 1522, 856)
  local windows = { bnet }
  local h = world(windows)
  h.remove(DP3); h.advance(1500); h.add(DP3); h.advance(1000)
  windows[1] = win("0x9", "steam_app_battlenet", "Battle.net", DP2, 1, false, 1080, 333, 1280, 800)
  h.advance(2000)
  local new = windows[1]
  check("re-created: back on its workspace", new.workspace.id == 14)
  check("re-created: floating again", new.floating)
  check("re-created: geometry restored",
    new.at.x == 1916 and new.at.y == 2014 and new.size.x == 1522 and new.size.y == 856)
end

-- --- windows that could be mistaken for the lost one --------------------------
do
  local windows = { win("0x1", "app", "Doc", DP3, 14, true, 100, 1500, 400, 300) }
  local h = world(windows)
  h.remove(DP3); h.advance(1500); h.add(DP3)
  windows[1] = win("0x8", "app", "Doc", DP2, 1, true, 10, 10, 400, 300)
  windows[2] = win("0x9", "app", "Doc", DP2, 1, true, 20, 20, 400, 300)
  h.advance(5000)
  check("ambiguous match is not guessed", #h.log == 0)
end
do
  local twin = win("0x2", "app", "Doc", DP2, 1, true, 10, 10, 400, 300)
  local windows = { win("0x1", "app", "Doc", DP3, 14, true, 100, 1500, 400, 300), twin }
  local h = world(windows)
  h.remove(DP3); table.remove(windows, 1); h.advance(1500); h.add(DP3); h.advance(5000)
  check("a same-titled window that was already open is not claimed", #h.log == 0)
end

-- --- windows that are never recorded -----------------------------------------
do
  local scratch = win("0x1", "ghostty", "scratch", DP3, -98, true, 500, 1700, 800, 600)
  scratch.workspace.special = true
  local game = win("0x2", "game", "Game", DP3, 16, true, 0, 1440, 3440, 1440)
  game.fullscreen = 2
  local h = world({ scratch, game })
  h.remove(DP3); scratch.at = { x = 0, y = 0 }; game.at = { x = 5, y = 5 }; game.size = { x = 9, y = 9 }
  h.advance(1500); h.add(DP3); h.advance(5000)
  check("special workspace window skipped", not touched(h.log, "0x1"))
  check("fullscreen window keeps its geometry", not touched(h.log, "0x2"))
end

-- --- a workspace left on the other monitor, which now shows it ----------------
do
  local game = win("0x1", "game", "Game", DP3, 16, true, 0, 1440, 3440, 1440)
  game.fullscreen = 2
  local term = win("0x2", "ghostty", "shell", DP2, 1, false, 12, 38, 1700, 1390)
  local h = world({ game, term })
  h.focused = term; h.advance(5000)
  h.remove(DP3); h.on[16] = "DP-2"; h.view["DP-2"] = 16; h.advance(1500)
  h.focused = game -- shown again, it took the focus
  h.add(DP3); h.advance(1000)
  check("a workspace left behind goes back to its monitor", h.on[16] == "DP-3")
  check("the other monitor shows what it showed before", h.view["DP-2"] == 1)
  check("the bottom monitor's view is left alone", h.view["DP-3"] == 11)
  check("focus returns to the window that had it", h.log[#h.log] == "focus address:0x2")
  local before = #h.log
  h.advance(5000)
  check("nothing more once everything is home", #h.log == before)
end

-- --- a monitor that stays away -----------------------------------------------
do
  local w = win("0x1", "app", "Doc", DP3, 14, true, 100, 1500, 400, 300)
  local h = world({ w })
  fold(w, 3); h.remove(DP3); h.advance(61000)
  h.add(DP3); h.advance(5000)
  check("snapshot expires after a minute", #h.log == 0)
end

os.exit(fail)
LUA
