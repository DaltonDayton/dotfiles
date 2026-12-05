-- Float on the right edge of whatever workspace they open on: TSM on top, the launcher below.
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
-- Its GxMaximize asks X11 for (0,0); Hyprland lays XWayland monitors
-- in a row and converts that relative to the window's current monitor, so on the
-- lower of two stacked monitors the window lands one monitor-width off the left
-- edge. The request arrives after mapping (and again on display changes), so a
-- static move rule doesn't hold: watch the position for a while after it opens.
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
local function send_wow_to_games(window)
  local games = bottom_monitor()
  if not games then return end
  local id = o.workspaces.workspace_id(games, 6)
  hl.dispatch(hl.dsp.window.move({
    workspace = tostring(id), follow = not launched[window.address], window = "address:" .. window.address,
  }))
  launched[window.address] = true
end
hl.on("window.destroy", function(window) launched[window.address] = nil end)
local function keep_wow_on_screen(window)
  local m = window.monitor
  if not m or not window.mapped or window.title ~= "World of Warcraft" then return end
  if window.at.x < m.x or window.at.y < m.y then
    hl.dispatch(hl.dsp.window.move({ x = m.x, y = m.y, window = "address:" .. window.address }))
  end
end
hl.on("window.open", function(window)
  if window.class ~= "steam_app_battlenet" then return end
  local sent = false
  local function check(left)
    -- The title can arrive after the window maps.
    if not sent and window.title == "World of Warcraft" then
      sent = true
      send_wow_to_games(window)
    end
    keep_wow_on_screen(window)
    if left > 0 then
      hl.timer(function() check(left - 1) end, { type = "oneshot", timeout = 1000 })
    end
  end
  check(30)
end)
