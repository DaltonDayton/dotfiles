-- == Alt+Shift+Space swaps Hex's speech model, F9 starts and stops Annotate
-- Dictation itself stays on Omarchy's keys (Alt+Space toggle, Right Alt hold).
-- Hex leaves its own shortcuts unbound on Omarchy, so its model swap (the
-- current model and the one saved in model_switch_other) is bound here. The
-- swap is silent, hence the notification, which also carries a failure.
if o.cmd_present("hex") then
  o.bind("ALT + SHIFT + SPACE", "Swap dictation model",
    [[notify-send -t 3000 Hex "$(hex model switch 2>&1 | cut -d';' -f1)"]])
  -- Annotate (screen recording with drawing and narration) starts and stops
  -- on F9, the key Hex names for it but cannot bind itself here.
  o.bind("F9", "Hex Annotate", "hex annotate toggle")
end

-- == Dictation keys let Hex paste
-- Hyprland puts Omarchy's bin first on PATH for what keys launch, so the
-- adapter in ~/.local/bin (see its header) is never found by name. The stock
-- keys are bound again with ~/.local/bin ahead, still through omarchy-dictation
-- for its lock and backend choice. Mirrors default/hypr/bindings/dictation.lua.
if o.cmd_present("hex") and o.dictation_installed() then
  local dictation = [[PATH="$HOME/.local/bin:$PATH" omarchy-dictation ]]
  o.rebind("ALT + SPACE", "Toggle dictation", dictation .. "toggle")

  local hold = { ignore_mods = true }
  local keys = { "ALT + Alt_R" }
  if require("default.hypr.keyboard").altgr() then
    hold.long_press, hold.non_consuming = true, true
    table.insert(keys, "ISO_Level3_Shift")
  end
  for _, key in ipairs(keys) do
    hl.unbind(key)
    o.bind_hold(key, "Start dictation (push-to-talk)", dictation .. "start", "Stop dictation (push-to-talk)", dictation .. "stop", hold)
  end
end
