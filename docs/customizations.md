# Customizations

Everything on this machine that differs from stock Omarchy, and why. The repo's
features are the first section; the rest is what the repo cannot own yet, kept
here so an Omarchy update can be checked against it. Review workflow and the
automatic checks: `./omarchy-review` (README).

Reviewed against omarchy 4.6.1-1 on 2026-12-09 (desktop); the 4.5.0-3 attention items were worked through on 18 and 19 November. The full audit that
seeded this file is `~/Documents/omarchy-config-report.html`.

## Dotfiles features (desktop profile)

One line per feature, from its `about`. Keys and settings each one layers over
stock, where that matters for a review:

- **bar-tweaks**: clock format `ddd d MMM HH:mm`, battery percentage.
- **basics**: git `[include]` (delta as pager, with line numbers and n/N navigation), lazygit diffs through delta, bash aliases, starship SSH hostname, Claude as agent, screensaver off, shell font size, omarchy-review hook, playerctl, git-delta.
- **battlenet-tsm**: TSM in its own Wine prefix with Battle.net, floating right on slot 4 of the bottom monitor; WoW fullscreen on the games workspace.
- **agent-rules**: `~/.agents/AGENTS.md` is a link into this repo (stock is an empty file with a header). It holds the Omarchy package, settings and browser rules, and five rules for working with me (wait for a go, a question is not a go-ahead, report only what was observed, simplest approach first, check an off-topic message is in the right chat). Omarchy links it into every harness (`omarchy agent instructions`), so Claude Code, Antigravity, OpenCode, Codex and Pi all read it. For Claude Code only: `~/.claude/rules/ask-in-chat.md` (questions come as numbered Q1/a-b lists in chat, not through the question tool) and `~/.claude/rules/code-review.md` (PR reviews are drafted and shown first, never posted without sign-off); the mechanics for anchoring, suggestions and review status are the `pr-review-mechanics` skill (a link at `~/.claude/skills/pr-review-mechanics`), loaded only when reviewing. The rules sit in `rules/` so `~/.claude/CLAUDE.md` can stay Omarchy's link.
- **claude-settings**: sets six keys in Claude Code's `settings.json`, which is otherwise Claude Code's own file: an `AskUserQuestion` deny, empty commit and PR attribution (no trailers, no session link), output style Concise, vim editor mode, theme auto, 24-hour time. What the keys held before is kept in `~/.local/state/dotfiles/claude-settings.before.json`, and dropping the feature puts it back. By hand next to that: the herdr `SessionStart` hook that `herdr integration install claude` writes (with `~/.claude/hooks/herdr-agent-state.sh`).
- **agent-browser**: the automation browser the rules above point agents at. `~/.playwright/cli.config.json` (system Chromium with class `agent-browser`, 1920x1080, `file:` URLs allowed) is a link, and setup registers the `chrome-devtools` MCP server for Claude Code at user scope on the same class, with its profile in `~/.cache/agent-browser`. Installs `chromium` where it is missing. The window rule that parks that class on `special:playwright` is in special-workspaces.
- **teach-skill**: `/teach` skill for Claude Code, a link at `~/.claude/skills/teach` to a copy of `mattpocock/skills` (`skills/productivity/teach`, commit 6227b3e, MIT). Run in a folder per topic; it keeps the mission, resources, lessons and learning records there. Only runs when typed. Update by re-copying the files from upstream.
- **pstack**: the pstack workflow on three harnesses. Antigravity and OpenCode are installed first where missing (`omarchy-install-ai-cli`, what Install > AI runs); Claude Code is not, and is skipped where absent. Claude Code: `pstack@pstack-claude` through `claude plugin`, model sheet in `~/.claude/rules/pstack-models.md` (Sonnet for features, Opus for bug fixes and review panels). Antigravity: `npx open-pstack --only agy` (without plugin agents), `~/.gemini/config/pstack-models.md` (every role inherits the session model). OpenCode 2: the `github:michael-denyer/pstack-claude#main` plugin, and `~/.config/opencode/pstack-models.md` (`claude-agent/*` for Claude, `google-ai-plan/*` for Gemini) wired into `opencode.json`.
- **cursor-bibata**: Bibata-Modern-Ice cursor (env in `hypr.lua`).
- **desktop-extras**: nfs-utils for `/mnt/stash`, ASMedia USB4 udev fix.
- **firefox-session**: menu Reboot, Reboot to BIOS (Alt on Reboot), Shutdown and Logout run `firefox-session exit`, which records where the Firefox windows and the herdr terminal sit, quits Firefox with its own Ctrl+Q sent through Hyprland (stock closes windows one by one, and Firefox then restores only the last; a signal kills it and it comes back from a stale recovery file), then hands over to `omarchy system`. A shutdown that skips the menu (the updater's reboot prompt, `omarchy system reboot`) still closes window by window, so login first runs `firefox-session repair`: windows Firefox recorded as closed in the session's last 5 seconds are moved back to the open set in `sessionstore.jsonlz4`, after a dated copy is taken. Login then runs `firefox-session restore`: opens Firefox and herdr and puts each window back on its workspace, in order and at its width. A window is recognised by its tab set, read from the Firefox session file, so a changed active tab does not lose its spot; what it saw goes to `~/.local/state/firefox-session/restore.log`. `setup` turns off the Ctrl+Q confirmation (`browser.warnOnQuitShortcut` in the profile's `user.js`), which would stall the quit. An hourly user timer keeps 3 days of session-file copies in `~/.local/state/firefox-session/backups`; a 10-minute one re-records the window layout while Firefox is open, so a shutdown that skipped the menu restores a recent one.
- **dev-envs**: Go, .NET, Node via `omarchy install dev-env`. No mise Python: its shim would shadow the system `python3` that pacman-installed scripts need; Python projects use uv.
- **font**: CaskaydiaMono Nerd Font (as `omarchy font set` does).
- **ghostty**: default terminal, font-size 10 and opacity 0.9 layered over Omarchy's config.
- **hypr-tweaks**: binds SUPER+CTRL+ALT+arrows (move), SUPER+CTRL+arrows (resize 25px, repeating; Left/Right override stock group focus), SUPER+U (focus other monitor), SUPER+R (every monitor back to its workspace 1). Pins `dwindle.force_split 0`, `input.touchpad.natural_scroll true`, `misc.focus_on_activate false`, `cursor.warp_on_change_workspace 0`. Rules: Firefox opaque on YouTube. Handlers: recentre off-screen floats, pull floats home after monitor reconnect.
- **local-wallpapers**: wallpapers that live on this device only (`~/.config/omarchy/backgrounds/.local`, 65 files tagged per theme in a manifest) behind two Appearance rows, Local Backgrounds and All Local Backgrounds, via `omarchy-bg-local` and two rows `setup` writes into the shared menu extension file (`menu_set`). Replaced the theme-tweaks toolkit on 2026-11-19.
- **idle-inhibit-audio**: no idle lock while audio plays.
- **monitors-desktop**: stacked 3440x1440 ultrawides, scale 1 (snapshot of `monitors.lua`); the display panel's saved choices are switched off, so the file alone sets the monitors.
- **nightlight-sunset**: hyprsunset at sunset/sunrise (snapshot of `hyprsunset.conf`); coordinates from the hand-made `~/.config/nightlight/location`.
- **nvim**: personal Neovim config, Omarchy's LazyVim moved aside.
- **openrgb**: replays the "default" profile at login.
- **restore-after-reconnect**: a 5 s sampling timer plus handlers on monitor removed / added. Samples every window while all monitors are present; when one drops and returns within a minute, puts each of its windows back on its workspace, floats at their position and size, sends a workspace left on the other monitor home and returns each monitor to the workspace it showed (the bottom monitor drops for a second on every wake).
- **special-workspaces**: binds SUPER+ALT+O (Obsidian), SUPER+ALT+B (Playwright), SUPER+SHIFT+ALT+O.
- **ssh-pve**: SSH host entries for pve, the laptop and the desktop over Tailscale (the two computers have different user names); the address comes from the hand-made `~/.ssh/pve.local`.
- **unity**: Unity Editor opaque, Neovim as script editor.
- **unreal**: Unreal/Blender window rules, 10 GB NVIDIA shader cache, nvim-ue.
- **dictation**: installs Hex where it is missing (`omarchy default dictation hex`, which also makes it the dictation backend) and downloads the two speech models named in `settings.json` when they are missing. Hex settings pushed through its CLI (Parakeet Unified English with language `en` as the dictation model, the Parakeet Ultra Labs toggle left on, `paste_with_shift` on, `model_switch_other` = Cohere Transcribe 2 with language `auto`, `labs.model_switch_shortcut` on; if a download fails the model in use stays), 19 vocabulary terms and their misheard spellings added if missing, `hex.config.ts` copied to `~/.config/hex/` with a `dotfiles` Output step enabled in the default mode (the speech model writes a spoken "dot files" as `.files` joined to the word before it, which no whole-word vocabulary rule can match), ALT+SHIFT+Space swaps the speech model and F9 toggles Hex Annotate (`hex annotate toggle`), both bound only when `hex` is installed. `~/.local/bin/omarchy-dictation-hex` replaces Omarchy's adapter for the stock keys, which `hypr.lua` binds again with `~/.local/bin` ahead on `PATH` (Hyprland puts Omarchy's `bin` first for what keys launch): it stops without `--print`, so Hex pastes with Ctrl+Shift+V and puts the previous clipboard back, where stock pastes through `wl-copy` and leaves the dictation on the clipboard. Tracked as a snapshot in `upstream`. Hex's YOLO mode (Return after the paste) still does nothing on these keys: it only follows Hex's own shortcut, which is unbound. Left that way on 2026-12-21.
- **yt-transcript**: YouTube URL to text via whisper.cpp; its large-v3-turbo model is a manual download into `~/.local/share/yt-transcript/models/`.

Snapshots (`features/*/upstream`, 3-way merged by `omarchy-diff`): `starship.toml`,
`hypr/monitors.lua`, `hypr/hyprsunset.conf`, bar `Workspaces.qml`
(bar-workspaces, currently off the profile).

## Set through Omarchy commands (not in the repo)

Omarchy knows about these; a reinstall would not. `omarchy-review` diffs the
shell.json keys every run.

- **Bar** (`omarchy bar set`, Appearance menu, tray right-click): background `glassy`; `tornikegomareli.spaces` in place of the stock workspace switcher (`perMonitor`, `showApps: hoverOnly`; `omarchy.workspaces` taken off the bar); `bitr0t.system-monitor` widget on the left (chip mode instrument; cpu, memory, k10temp Tctl); elsewhen with five cities, 24h; power `showPercentage`; tray pins steam, discord, NordVPN, wine TSM; `omarchy.tailscale` widget (Tailscale installer); keyboard layout, Tailscale, Bluetooth and `navjottomer.printer` moved into the tray drawer (`omarchy bar move <id> --section tray`); dock reduced to `visibility: hidden` (the 4.6 migration default).
- **Plugins** (`omarchy plugin add`, unsandboxed): `bitr0t.system-monitor` (rmacy/omarchy-system-monitor v1.2.2), `navjottomer.printer` (navjottomer/omarchy-printer v1.1.6), `tornikegomareli.spaces` (tornikegomareli/omarchy-spaces v1.8.0), `io.github.sirjul1337.lock-explorer` (SirJul1337/omarchy-lock-explorer v2.1.0; takes over the lock screen, so `omarchy.lock` sits in `disabledPlugins`; design `poster`; a hand-added `style.lockscreen` menu entry opens its picker).
- **Themes** (`omarchy theme install`): amekoji, aura, bauhaus, crimson, crimson-gold, dracula, dreamwave, florida-man, lavender, sakura, sakura-mochi, sakurazuki, snow_black. Current: stock catppuccin.
- **Fonts**: CaskaydiaMono (font feature), ttf-firacode-nerd also installed from the font menu.
- **Defaults**: agent claude (basics), dictation hex (Setup > Defaults > Dictation; stock is superwhisper), browser Firefox for http/https/html (stock is Chromium), terminal ghostty (ghostty feature; `omarchy default terminal` writes `~/.config/xdg-terminals.list`).
- **Wallpapers for stock catppuccin**: 11 files plus one symlink in `~/.config/omarchy/backgrounds/catppuccin/` (the per-theme user folder Install > Style > Background opens). Moved out of the catppuccin_custom fork, removed 2026-11-19.
- **Wallpapers for stock nord**: 1 file in `~/.config/omarchy/backgrounds/nord/` (moonlit mountains, added 2026-12-09).
- **Weather**: set to the home town.
- **DNS** (`omarchy dns`): AdGuard on pve, Quad9 fallback. Writes `resolved.conf` and `20-omarchy-dns.conf`.
- **Installers**: Steam, Battle.net (umu, `~/Games/battlenet`), Heroic, Minecraft, Tailscale (+ `tailscaled`, `omarchy-tailscale-receive`), NordVPN (`nordvpnd`), Windows VM, Tailscale admin webapp, owe wallpaper engine (`owed.service`, `theme-set.d/10-owe-sync`).
- **Hooks**: `theme-set.d/10-owe-sync` (owe).

## By hand (no record anywhere else)

Candidates for features when they earn it; until then this list is the record.

Config under `~`:
- `~/.config/fontconfig/fonts.conf`: monospace alias bound to CaskaydiaMono so GTK/Qt match the terminals.
- `~/.config/git/config`: hand `[user]` and `[credential]` blocks beside the basics include. `config.local` (2026-11-18): SSH signing with `~/.ssh/id_ed25519.pub`, `commit.gpgsign`, `tag.gpgsign`, `allowed_signers`. Key registered on GitHub as a signing key ("desktop") the same day.
- `~/.config/git/ignore`: `**/.claude/settings.local.json`.
- `~/.bashrc`, `~/.bash_profile`, `~/.profile`, `~/.zshrc`: installer lines (the uv installer's `~/.local/bin/env` PATH script, left after its binaries were removed for the packaged uv; Unity CLI PATH).
- `~/.config/wireplumber/wireplumber.conf.d/`: `bluetooth-a2dp-autoconnect.conf`, `kef-lsx-no-suspend.conf` (KEF LSX II LT firmware stops on suspend).
- `~/.config/omarchy/branding/about.txt`, `screensaver.txt`.
- `~/.XCompose`, GTK bookmarks (Downloads, Projects, Pictures, Videos, the 4TB disk; Folio shows them as pinned folders), leftover Nautilus dconf prefs (Nautilus left with 4.6), scheme handlers from installers (claude-cli, curseforge, unityhub).
- Desktop files: Blender tarball (`~/software`, `~/.local/bin/blender`), Unity Hub/Editor, 6 Steam shortcuts.

System (`/etc`, services):
- `/etc/fstab`: NTFS `/mnt/4TB_HDD` (ntfs3 refuses the volume whenever Windows leaves it dirty; `sudo ntfsfix -d /dev/sdc1` clears it, a Windows `chkdsk /f` with Fast Startup off stops it recurring), `/mnt/1TB_HDD` (full by design: Stash data), NFS automount `/mnt/stash`.
- `/etc/default/limine`: `efi_pstore.pstore_disable=0` (crash investigation). `systemd-pstore.service` enabled 2026-11-18 so records land in `/var/lib/systemd/pstore` after a reset.
- `/etc/NetworkManager/conf.d/30-homelab-search.conf`: search domain `home.arpa`.
- `/etc/ufw/user.rules`: allow udp 5353 from the LAN (mDNS).
- `/etc/systemd/system/nordlynx-dnssec.service`: `resolvectl dnssec nordlynx no` when the NordVPN link appears.
- `/etc/cups/printers.conf`: Brother HL-L3220CDW default printer. The orphaned `cups-browsed` drop-in was removed 2026-11-19.
- `/etc/udev/rules.d` ASMedia rule (desktop-extras installs it).
- LUKS header backup for the system disk (taken 2026-11-25): on the NAS, in the admin user's home under `keys/`, outside every share. Nothing on this machine holds a copy. Retake it after changing a passphrase or key slot.

Packages outside any feature: CurseForge, discover-overlay-git, gameconqueror/scanmem, vulkan-tools, bob, git-lfs, android-tools (+ udev, adbusers), freerdp, yazi, openbsd-netcat, graphify; stock `linux` kernel kept beside linux-omarchy on purpose (decided 2026-11-19): a boot fallback and a way to rule the Omarchy kernel in or out of the hard-reset investigation. Switch with `omarchy kernel set`. Cost: NVIDIA dkms and initramfs build twice per kernel update.

Dictation (2026-12-19): Hex is the default and the only backend installed, on stock keys (Alt+Space toggle, Right Alt hold). The dictation feature owns the settings, vocabulary and the adapter that lets Hex paste; Parakeet Unified English is the dictation model since 2026-12-21 (more accurate here than Parakeet Ultra), and Parakeet Ultra and Cohere Transcribe 2 were downloaded by hand. Voxtype and Superwhisper were uninstalled through Remove > Dictation and their data deleted. Left from Superwhisper's installer, kept until it is known whether Hex needs them: `environment.d/90-superwhisper-accessibility.conf`, `--force-renderer-accessibility` in `chromium-flags.conf`, gsettings `toolkit-accessibility=true`.

## Laptop profile differences

The sections above describe the desktop. The laptop (single 3200x2000 panel, scale 2,
Intel Arc) follows it except here. Brought level with the desktop on 2026-12-08,
omarchy 4.6.0-1.

- **Features only here**: **lid-hibernate** (suspend, then hibernate after 60 min).
- **Desktop features not here**: battlenet-tsm, desktop-extras, monitors-desktop, openrgb, overlayed, restore-after-reconnect, unity, unreal, yt-transcript. Hardware or apps this machine does not have.
- **local-wallpapers**: enabled, folder and manifest empty until wallpapers are copied over by hand.
- **Bar**: background `none`, same Elsewhen cities; system monitor shows cpu and memory only (no k10temp); no tray pins, no tailscale widget, no `omarchy.camera` widget (stock carries one since 4.6); `superwhisper.panel` in tray; dock `visibility: hidden` as on the desktop; `io.voxtype.settings` in `plugins`.
- **Themes**: rose-pine-dark current. Installed extras: bauhaus, ghost-pastel, rose-pine-dark, rose-pine-moon, void.
- **Wallpapers for stock nord**: 1 file in `~/.config/omarchy/backgrounds/nord/` (moonlit mountains, added 2026-12-25).
- **Dictation**: superwhisper default, `voxtype.service` disabled, as on the desktop (2026-11-19).
- **Hooks**: `post-update.d/setup-fingerprint.hook`, `install-voxtype.hook` (Omarchy-installed).
- **Monitors**: `~/.config/hypr/monitors.lua` is the unedited stock file (4.6 rewrote it; its auto scale gives 2), not a snapshot.
- **By hand, also present**: fontconfig monospace alias, wireplumber drop-ins, `~/.XCompose`, `~/.config/nightlight/location`, `~/.ssh/pve.local`.
- **By hand, signing**: git `config.local` (SSH signing with this machine's `~/.ssh/id_ed25519.pub`, `commit.gpgsign`, `tag.gpgsign`, `allowed_signers`) and `~/.config/git/ignore`, set up 2026-11-19. Key registered on GitHub as a signing key ("laptop").
- **Not carried over**: the desktop's `/etc` changes (fstab mounts, pstore, homelab search domain, ufw mDNS rule, nordlynx unit, printer), DNS to the homelab AdGuard, the second kernel.
