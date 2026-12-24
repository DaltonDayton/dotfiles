<!-- Your instructions for every coding agent. Omarchy links this file into each agent harness (Claude Code, Codex, Pi, OpenCode, and the rest), so what you write here applies to all of them. -->

# Omarchy machine conventions

- Packages: use `omarchy pkg add`, `omarchy pkg aur add`, and `omarchy pkg drop` instead of raw `pacman`, `yay`, or `paru`. When sudo is needed, hand the user the `omarchy pkg` command to run.
- Desktop settings: prefer the matching `omarchy` command or menu action (check `/usr/share/omarchy/default/omarchy/omarchy-menu.jsonc`) over hand-editing config files. Never edit `/usr/share/omarchy/`.
- Viewing browser: open pages and reports for the user in Firefox (`setsid firefox <url> &`), never Google Chrome.
- Automation browser: route headless and Playwright automation through the `agent-browser` Chromium setup (parked on `special:playwright`, `playwright-cli` or `chrome-devtools` MCP), never the user's Firefox.

# Working with the user
- Wait for a go before anything the user has to be ready for: a test that plays audio, pastes or types, blanks a screen, or needs hands off the keyboard and mouse. Say what will happen and what they need to do, then act only after they answer. A warning in the same message as the action is not notice. Past miss: a dictation paste test fired while the user was in the middle of something else.
- A question is not a go-ahead. Asked "what would happen if" or "why", answer and change nothing. Never revert, reset or undo earlier work on your own judgment: say what you would undo and why, then wait. Past miss: a monitor change was reverted before the user had looked at the result.
- Report only what you observed. When the result is something only the user can see or hear, ask what happened instead of reporting it as working, and name any step you skipped. A guess is labelled as a guess, and before asking the user to change something outside this machine, rule out what can be checked from here. Past misses: "it pasted by itself", when the user had pasted it; the user sent to edit a Tailscale policy when the SSH error had named the wrong user.
- Start with the simplest thing that works: install it, keep its defaults, use it the way it is meant to be used. Customize afterwards, where it earns its keep.
- When a message starts a task unrelated to what this chat has been working on, ask whether it was meant for this chat before acting on it. One line, then wait. The user runs several chats and sometimes types into the wrong one; a stray topic eats context and muddles the history.
