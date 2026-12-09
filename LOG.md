# Change log

Newest first. Each entry: what changed, why, and anything left open.
Entries for the Windows port are prefixed **[Windows]**.

## 2026-12-09: Mauve removed everywhere (grey Mokka themes)

- `theme/greyify.py` copies each garuda-mokka theme into `~` under a new name and recolours purples
  (exact Catppuccin mauves -> subtext0/overlay1, any other violet -> same lightness in Mocha blue-grey;
  SVG, SVGZ, CSS, INI colour triples, PNG pixels). Then applies: Plasma theme `Mokka-Grey`, Kvantum
  `MokkaGrey`, colour scheme `MokkaGrey`, window borders `CatppuccinMocha-Grey` (also the top bar
  window-buttons applet), GTK `Catppuccin-Grey-Dark`, cursor `catppuccin-mocha-light-cursors`.
- Left alone on purpose: pinks, `#ff00ff` SVG layout markers, Konsole's ANSI magenta.
- Icons: Tela-circle-dracula has purple folders. Needs `sudo pacman -S tela-circle-icon-theme-grey`
  (official repo), then re-run the script; it switches to `Tela-circle-grey-dark` when present.
- Backups of the previous settings: `~/.config/theme-backup-before-grey/`.
- Health check warns if any of these themes stops being selected (e.g. Mokka global theme re-applied).

## 2026-12-09: Update-proofing pass for today's changes

- `widget-check.sh` now also checks: grey accent still in `[Colors:Selection]` (a colour-scheme re-apply
  would bring purple back), `~/.face.icon` exists, right panel `floating=0`, Raised preset keeps top 2,
  and that `pyside6` + `plasma6-applets-panel-colorizer` are marked explicitly installed.
- Why the package check: pyside6 was only pulled in by FreeCAD, and Panel Colorizer only by `garuda-mokka`.
  Removing FreeCAD or Garuda dropping the dependency would make them orphans, and an orphan cleanup
  would delete them, killing the search bar/clock sheet or the panel styling.
  Fixed: the user ran `sudo pacman -D --asexplicit pyside6 plasma6-applets-panel-colorizer`; check passes.
- Everything else lives in `~` (plasmoids in `~/.local/share`, presets in `~/.config/panel-colorizer`,
  icons in this repo), which pacman never touches.

## 2026-12-09: Greeting, grey logo, right panel no longer floats

- New `greeting/` plasmoid (`local.greeting`) swapped in for `org.kde.windowtitle` (applet 5).
  Focused app → its name (as before); empty desktop → "● Good morning/afternoon/evening/night, Tej"
  instead of the static "Mokka KDE 🌿". Name comes from KUser full name.
- Kickoff icon → `icons/garuda-grey.svg` (Tela logo with the rainbow mapped to overlay2/subtext0/subtext1).
- Right vertical panel (Panel 33): `floating=0`, so no gap from the screen edge on the empty desktop.
- Backups: `~/.config/plasma-org.kde.plasma.desktop-appletsrc.bak-greeting`, `~/.config/plasmashellrc.bak-float`.
- `widget-check.sh` now also checks the greeting widget and grey logo are still in place.
- Avatar: KDE's initials avatar had a fixed purple. Now `~/.face.icon` = `icons/avatar.png`
  (grey `#6a6e83` circle with "TL", same as the clock pill). Regenerate with magick if the initials change.
- Top bar items raised 2px: Panel Colorizer per-widget margin top 2 / bottom 6 (was 4/4 in Carbon, off in
  the system "Mokka Top Panel" preset). Set in both presets: new user copy
  `~/.config/panel-colorizer/presets/Mokka Top Panel Raised/` (now the "normal" autoload state) and
  `Mokka Carbon No Border`, plus the live applet 10 config. Backup: `appletsrc.bak-padding`.
  Dead ends (don't retry): panel thickness 28 only shrinks items; Colorizer *panel* padding does nothing
  on 6.8; Mokka `panel-background.svgz` margin hints don't affect item position.

## 2026-12-09: Purple accent → grey

- System: `plasma-apply-colorscheme --accent-color "#a6adc8"` (Catppuccin subtext0), plus the
  visited-link color in every color group set to the same grey. Backup: `~/.config/kdeglobals.bak-accent`.
  Panel clock pill, selections, both Panel Colorizer instances (they use the system highlight)
  follow automatically.
- Code: new `Mocha.accent` in `mocha.js` (both copies); every `Mocha.mauve` use now points at it
  (tabs, today, selection, focus rings, CPU pill, search highlight, event dots…).
- Reference screenshots in `docs/screenshots/` retaken in grey; porting doc updated.
- Still purple, not theme-controlled: the "TL" user avatar (KDE derives an initials avatar color
  from the name; setting a profile picture replaces it). Dock auto-hides; its outline uses the
  system highlight so should be grey, but wasn't visually confirmed.

## 2026-12-09: Handoff notes for a Windows port

- User will clone this repo on their Windows PC, where a separate Claude session builds a
  Windows version of the clock sheet (top bar). Added `PORTING-WINDOWS.md` (scope, behaviour and
  visual spec, Linux→Windows mapping, reusable vs. Linux-only code, questions to ask the user)
  and reference screenshots in `docs/screenshots/`. `CLAUDE.md` now points Windows sessions there.

## 2026-12-09: GitHub tab reworked (heatmap removed)

- User found the contribution heatmap not useful. Repos list moved to the top; the heatmap
  was replaced (user picked ideas 1, 3, 6 of 6 offered) by a card for the hovered repo:
  local sync status ("2 uncommitted changes · 2 commits to push") with a Push button,
  its last 3 commits (click opens), and quick actions: New repo, Profile, Site, Copy clone URL.
- Repo rows show a local sync badge (↑ unpushed, ● uncommitted, ↓ behind, ✓ synced) for repos
  cloned on this PC. Only `kde-desktop-widgets` is cloned here currently.
- "Behind" only reflects the last fetch (no automatic `git fetch`).
- Push button not click-tested by Claude (it would really push); user should try it.
- Ideas not picked: notifications inbox, Actions/deploy status, open issues & PRs.

## 2026-12-09: GitHub tab on the clock sheet

- New third tab (sheet only; the panel's fallback popup still has 2 tabs): contribution heatmap
  (Mocha greens, month labels, hover a square for its count, total + streak) and the 6 most
  recently pushed repos (lock icon for private, language, "pushed X ago"; click opens browser).
- Data: one `gh api graphql` call from Python (async QProcess), cached to
  `~/.cache/clocksheet-github.json`; refresh on tab open (max every 5 min) or the ↻ button.
- Tab switcher width now scales with the number of tabs.
- Note: today's commits show 0 contributions because GitHub only counts private-repo commits
  if "Include private contributions" is enabled on the user's profile.

## 2026-12-09: Moved repo to ~/Documents/projects

- Renamed `~/Documents/test` → `~/Documents/projects` (user's request). Updated paths in
  `widget-check.sh`, `searchbar/searchbar.py`, and both autostart entries
  (`~/.config/autostart/local.searchbar.desktop`, `local.widget-check.desktop`).
- Verified: search bar restarted from the new path, status OK, `widget-check.sh --now` passes.
- Pushed to a **private** GitHub repo: https://github.com/Tejlilboy/kde-desktop-widgets
  (gh CLI, HTTPS, logged in as Tejlilboy; visibility verified PRIVATE). Must stay private.

## 2026-12-09: Initial build (one long session)

**Clock Hub (panel clock)**
- Replaced the stock Digital Clock (same panel slot) with the `local.clockhub` widget: Mocha pill
  showing "Dec 9,  3:40 AM".
- Tabs: Calendar and System. Arrow keys / Ctrl+Tab switch tabs; the last tab is remembered.
- Calendar: custom Mocha month grid on Plasma's calendar backend (Julian dates, holidays,
  moon phases, week numbers), click a day for its events, scroll to change month.
  Stock Months/Years views were dropped.
- System: five vertical pill gauges (CPU mauve, GPU green, RAM blue, Wi-Fi teal, Battery yellow)
  + card with Swap / Disk / Network / Uptime. The CPU history graph was removed to make room.
  - GPU pill = RTX 2060 only (idles at 0% because the desktop runs on Intel).
  - Wi-Fi pill = signal strength (0–100%) + network name; not speed.

**Search bar (bottom, Meta+Alt)**
- PySide6 app with a LayerShell window grounded to the bottom edge with meniscus flares;
  top corners concentric with the search pill. Results via KRunner (apps, files, settings,
  calculator). Up/Down/Tab, Enter, Esc; closes on focus loss.
- Chosen over rofi/fuzzel: those can sit at the bottom but don't search files.

**Clock sheet (top, Meta+C or click the clock)**
- Same app, second window, grounded to the top edge; 405px tall, 610px body width.
  Header shows the time (the sheet covers the panel clock). Events card sits to the right.

**Panel**
- Removed the pink widget outlines Mokka shows when a window touches the panel: custom
  Panel Colorizer preset "Mokka Carbon No Border". Backup of the panel config from before:
  `~/.config/plasma-org.kde.plasma.desktop-appletsrc.bak-colorizer`.

**Update-proofing**
- Everything lives in `$HOME`, so updates never overwrite it. `widget-check.sh` runs 45s after
  login and checks that both widgets load (journal + app status file), that the shortcuts are
  registered, and that the no-border preset is in use; it sends a notification if not.
- The clock falls back to its built-in popup if the sheet app is down or the sheet fails to load
  (tested by deliberately breaking `ClockSheet.qml`).
- Garuda's snap-pac takes snapshots before each update, so the system can be rolled back.

**Repo**
- Local git repo (private, no remote). Identity set for this repo only.

**Open ideas offered, not done**
- Month/year picker on the calendar header.
- GPU pill: switch to Intel, show the busier GPU, or show two pills.
- Wi-Fi pill alternatives: throughput or link speed.
- Bring back the CPU history graph (thin strip or its own tab).
- Search bar: size/position tweaks, web search, "Recent files" behaviour.
