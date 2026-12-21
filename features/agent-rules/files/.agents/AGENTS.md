<!-- Your instructions for every coding agent. Omarchy links this file into each agent harness (Claude Code, Codex, Pi, OpenCode, and the rest), so what you write here applies to all of them. -->

# Omarchy machine conventions

- Packages: use `omarchy pkg add`, `omarchy pkg aur add`, and `omarchy pkg drop` instead of raw `pacman`, `yay`, or `paru`. When sudo is needed, hand the user the `omarchy pkg` command to run.
- Desktop settings: prefer the matching `omarchy` command or menu action (check `/usr/share/omarchy/default/omarchy/omarchy-menu.jsonc`) over hand-editing config files. Never edit `/usr/share/omarchy/`.
- Viewing browser: open pages and reports for the user in Firefox (`setsid firefox <url> &`), never Google Chrome.
- Automation browser: route headless and Playwright automation through the `agent-browser` Chromium setup (parked on `special:playwright`, `playwright cli` or `chrome-devtools` MCP), never the user's Firefox.
