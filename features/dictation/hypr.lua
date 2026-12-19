-- == Alt+Shift+Space swaps Hex's speech model
-- Dictation itself stays on Omarchy's keys (Alt+Space toggle, Right Alt hold).
-- Hex leaves its own shortcuts unbound on Omarchy, so its model swap (the
-- current model and the one saved in model_switch_other) is bound here. The
-- swap is silent, hence the notification, which also carries a failure.
if o.cmd_present("hex") then
  o.bind("ALT + SHIFT + SPACE", "Swap dictation model",
    [[notify-send -t 3000 Hex "$(hex model switch 2>&1 | cut -d';' -f1)"]])
end
