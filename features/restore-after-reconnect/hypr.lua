-- == Put windows back after a monitor drops and returns
-- The bottom monitor loses its link for a second or two on every wake from
-- screen-off. Its workspaces fold onto the other monitor and come back, but the
-- windows don't always: X11 apps resize to the whole monitor, re-create their
-- window on whatever workspace is active, or land a monitor-width off-screen,
-- and floats drift a pixel per round trip. A workspace can stay behind too:
-- Omarchy sends home only those holding a window as the monitor arrives, and an
-- app that hid its window for the drop shows it a moment later. Rather than a
-- rule per app, record every window on the monitor as it goes and put them back
-- once it has returned, their workspaces and what each monitor showed with them.
--
-- Hyprland has no event that fires before a monitor's workspaces are moved
-- (monitor.removed comes at the end of the teardown) and none for a float being
-- dragged, so the record is a sample taken every few seconds while every
-- monitor is present, and held from the moment one drops until it is restored.
-- Two restore passes: the second catches apps that re-create or re-place their
-- window a couple of seconds after the monitor is back.
local SAMPLE = 5000
local RESTORE_AT = { 1000, 3000 }
local EXPIRE = 60000 -- a long unplug must not yank windows back later
local latest = { views = {} } -- every window and each monitor's workspace, as of the last sample
local held = {} -- monitor name -> its windows, while it is away or being restored

local function record()
  local focused = hl.get_active_window()
  local saved = { views = {}, focus = focused and focused.address }
  for _, m in ipairs(hl.get_monitors()) do
    if m.active_workspace then saved.views[m.name] = m.active_workspace.id end
  end
  for _, w in ipairs(hl.get_windows()) do
    local ws = w.workspace
    if w.mapped and ws and not ws.special and w.monitor then
      saved[#saved + 1] = {
        monitor = w.monitor.name,
        address = w.address,
        class = w.class,
        title = w.title,
        workspace = ws.id,
        geometry = w.floating and w.fullscreen == 0
          and { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y } or nil,
      }
    end
  end
  return saved
end

-- The window a record describes: the same one, or, when the app re-created it,
-- the only window with its class and title that the sample had not seen.
local function find(entry, known, open)
  local match, count = nil, 0
  for _, w in ipairs(open) do
    if w.address == entry.address then return w end
    if not known[w.address] and w.class == entry.class and w.title == entry.title then
      match, count = w, count + 1
    end
  end
  return count == 1 and match or nil
end

local function restore(saved)
  local open, moved = hl.get_windows(), false
  for _, entry in ipairs(saved) do
    local w, g = find(entry, saved.known, open), entry.geometry
    if w then
      local target = "address:" .. w.address
      if not w.workspace or w.workspace.id ~= entry.workspace then
        hl.dispatch(hl.dsp.window.move({ workspace = tostring(entry.workspace), follow = false, window = target }))
      end
      local ws = hl.get_workspace(entry.workspace)
      if ws and ws.monitor and ws.monitor.name ~= saved.monitor then
        hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(entry.workspace), monitor = saved.monitor }))
        moved = true
      end
      if g and not w.floating then
        hl.dispatch(hl.dsp.window.float({ action = "on", window = target }))
      end
      if g and (w.size.x ~= g.w or w.size.y ~= g.h) then
        hl.dispatch(hl.dsp.window.resize({ x = g.w, y = g.h, relative = false, window = target }))
      end
      if g and (w.at.x ~= g.x or w.at.y ~= g.y) then
        hl.dispatch(hl.dsp.window.move({ x = g.x, y = g.y, window = target }))
      end
    end
  end
  -- A monitor that was showing a workspace now sent home fills the gap with
  -- anything, so each goes back to what it showed, and the focus to the window
  -- that had it: an app showing its window again takes it.
  if not moved then return end
  for name, id in pairs(saved.views) do
    local m = hl.get_monitor(name)
    if m and m.active_workspace and m.active_workspace.id ~= id and hl.get_workspace(id) then
      m:set_workspace(tostring(id))
    end
  end
  for _, w in ipairs(open) do
    if w.address == saved.focus then hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address })) end
  end
end

local function sample()
  if next(held) == nil then latest = record() end
  hl.timer(sample, { type = "oneshot", timeout = SAMPLE })
end
hl.timer(sample, { type = "oneshot", timeout = SAMPLE })

hl.on("monitor.removed", function(monitor)
  if not monitor then return end
  local name = monitor.name
  local saved = { known = {}, monitor = name, views = latest.views, focus = latest.focus }
  for _, entry in ipairs(latest) do
    saved.known[entry.address] = true
    if entry.monitor == name then saved[#saved + 1] = entry end
  end
  held[name] = saved
  hl.timer(function()
    if held[name] == saved and not saved.restoring then held[name] = nil end
  end, { type = "oneshot", timeout = EXPIRE })
end)

hl.on("monitor.added", function(monitor)
  local name = monitor and monitor.name
  local saved = name and held[name]
  if not saved or saved.restoring then return end
  saved.restoring = true
  for i, delay in ipairs(RESTORE_AT) do
    hl.timer(function()
      restore(saved)
      if i == #RESTORE_AT and held[name] == saved then held[name] = nil end
    end, { type = "oneshot", timeout = delay })
  end
end)
