-- Dual 3440x1440 ultrawides, stacked. This file alone sets the monitors: the
-- display panel's saved choices would otherwise override it per monitor, so a
-- change made there lasts only until Hyprland reloads.
omarchy_monitor_panel_settings = false

local omarchy_gdk_scale = 1
local omarchy_monitor_scale = 1

hl.env("GDK_SCALE", tostring(omarchy_gdk_scale))
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = omarchy_monitor_scale })

hl.monitor({ output = "DP-2", mode = "3440x1440@144", position = "0x0", scale = omarchy_monitor_scale }) -- AOC (top)
hl.monitor({ output = "DP-3", mode = "3440x1440@165", position = "0x1440", scale = omarchy_monitor_scale }) -- Samsung (bottom)
