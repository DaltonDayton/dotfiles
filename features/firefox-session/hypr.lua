-- Open Firefox and herdr at login and put their windows back where the last
-- reboot/shutdown/logout from the menu found them.
o.exec_on_start(os.getenv("HOME") .. "/.local/bin/firefox-session restore")
