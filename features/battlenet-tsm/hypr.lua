-- Float on the right edge of slot 4 of the bottom monitor: TSM on top, the launcher below.
-- TSM runs in its own prefix (class steam_app_tsm) inside a Wine virtual desktop of
-- this exact size (see battlenet-tsm), so the size here and there must match. The
-- move avoids window_w: the desktop window first requests the whole monitor, which
-- made monitor_w-window_w land it at x=-2.
o.window({ class = "^steam_app_tsm$" }, {
  float = true,
  size = { 1129, 530 },
  move = { "monitor_w-1132", "40" },
})
-- Battle.net's main window sometimes maps before its title is set, and in any case
-- restores its own saved 1280x800 centered geometry right after mapping, which
-- overrides a static rule. Place it once it has settled.
local function place_battlenet(window)
  local m = window.monitor
  if not m or window.title ~= "Battle.net" then return end
  local w, h = 1522, 856
  local target = "address:" .. window.address
  hl.dispatch(hl.dsp.window.float({ action = "on", window = target }))
  hl.dispatch(hl.dsp.window.resize({ x = w, y = h, relative = false, window = target }))
  hl.dispatch(hl.dsp.window.move({ x = m.x + math.floor(m.width / m.scale) - w - 2, y = m.y + 574, window = target }))
end
hl.on("window.open", function(window)
  if window.class ~= "steam_app_battlenet" then return end
  hl.timer(function() place_battlenet(window) end, { type = "oneshot", timeout = 1500 })
end)
-- Wine's activation requests otherwise warp the cursor on every open/close.
o.window({ class = "^steam_app_battlenet$" }, { focus_on_activate = false })
-- World of Warcraft opens on the games workspace (slot 6 of the bottom monitor) and
-- stays on-screen. The slot's workspace id depends on which monitors are connected,
-- and at login this file loads before the bottom one is, so a window rule would
-- carry the wrong id: work it out when the window opens.
-- As a plain window its GxMaximize asks X11 for (0,0), on regaining focus among
-- other times; Hyprland lays XWayland monitors in a row and converts that relative
-- to the window's current monitor, so on the lower of two stacked monitors the
-- window lands one monitor-width off the left edge. Hyprland ignores such requests
-- for a fullscreen window, and WoW never asks for fullscreen itself: make it
-- fullscreen as it opens, and watch the position for as long as it is open.
local function bottom_monitor()
  local bottom
  for _, m in ipairs(hl.get_monitors()) do
    if bottom == nil or m.y > bottom.y then bottom = m end
  end
  return bottom
end
-- Wine hides the window on a display change and shows it again, which arrives as
-- another open: only a launch should take you to the game. A window open as this
-- file loads (a config reload) has been launched already.
local launched = {}
for _, w in ipairs(hl.get_windows()) do launched[w.address] = true end
local function send_to_slot(window, slot, follow)
  local bottom = bottom_monitor()
  if not bottom then return end
  local id = o.workspaces.workspace_id(bottom, slot)
  hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = follow, window = "address:" .. window.address }))
end
local function send_wow_to_games(window)
  send_to_slot(window, 6, not launched[window.address])
  hl.dispatch(hl.dsp.window.fullscreen({ action = "set", window = "address:" .. window.address }))
  launched[window.address] = true
end
local function keep_wow_on_screen(window)
  local m = window.monitor
  if not m or not window.mapped or window.title ~= "World of Warcraft" then return end
  if window.at.x < m.x or window.at.y < m.y then
    hl.dispatch(hl.dsp.window.move({ x = m.x, y = m.y, window = "address:" .. window.address }))
  end
end
-- One watch per window; a newer open of the same address replaces it.
local watches = {}
local function start_watch(window, sent)
  if window.class ~= "steam_app_battlenet" then return end
  local watch = { sent = sent }
  watches[window.address] = watch
  local function check(left)
    if watches[window.address] ~= watch then return end
    -- The title can arrive after the window maps.
    if not watch.sent and window.title == "World of Warcraft" then
      watch.sent = true
      send_wow_to_games(window)
    elseif not watch.sent and window.title == "Battle.net" then
      -- The launcher's window can appear minutes after the click (a runtime update
      -- runs first), wherever you are by then: it goes to its slot, and you stay.
      watch.sent = true
      send_to_slot(window, 4, false)
    end
    keep_wow_on_screen(window)
    -- The prefix's other windows are dropped once they have had time to get a title.
    if window.title == "World of Warcraft" or left > 0 then
      hl.timer(function() check(left - 1) end, { type = "oneshot", timeout = 1000 })
    else
      watches[window.address] = nil
    end
  end
  check(30)
end
hl.on("window.open", function(window)
  if window.class == "steam_app_tsm" then send_to_slot(window, 4, false) end
  start_watch(window, false)
end)
-- A window open as this file loads is where it should be: only keep it on-screen.
for _, w in ipairs(hl.get_windows()) do start_watch(w, true) end
hl.on("window.active", function(window)
  if window and watches[window.address] then keep_wow_on_screen(window) end
end)
hl.on("window.destroy", function(window)
  launched[window.address] = nil
  watches[window.address] = nil
end)
