# Porting the top bar ("clock sheet") to Windows

For the Claude session on the user's Windows PC. Everything else in this repo targets
KDE Plasma on Linux; most of `CLAUDE.md` (Plasma commands, Wayland, paths) does **not** apply
on Windows. The design rules, the repo rules and `LOG.md` still do.

## Scope

Port **only the clock sheet**: the panel that drops from the top edge with three tabs
(Calendar, System, GitHub). Not the Linux search bar, the Plasma panel widget, or the Panel
Colorizer tweaks. Reference look: `docs/screenshots/clock-sheet-{calendar,system,github}.png`.

## Repo rules (same as Linux)

- Repo is **private**. Never change its visibility or add remotes. Push only when the user asks.
- Two machines share this repo: `git pull` before starting work, commit after each change.
- Put Windows code in **`windows/`**. Don't modify the Linux files unless asked.
- Add `LOG.md` entries prefixed **[Windows]**, newest first.

## What the sheet does (behaviour spec)

- **Opens with a global hotkey**: Meta+C on Linux. On Windows 11, Win+C is taken by
  Copilot/Chat, so ask the user which key to use (e.g. Win+Alt+C). Same key toggles it closed;
  Esc closes it; clicking anywhere else closes it (focus loss).
- **Left/Right arrows** (and Ctrl+Tab / Ctrl+Shift+Tab) cycle tabs. The **last tab is
  remembered** across restarts.
- On open, it **slides down** from above the screen edge (~280 ms, ease-out cubic).
- **Header**: current time (large, ~28px bold) and "Wednesday, December 9" (mauve, 13px bold)
  on the left; a pill tab switcher on the right (sliding mauve capsule behind the active tab).
- **Calendar tab**: month grid with week numbers; ‹ Today › buttons; scroll to change month;
  click a day to select it; today = solid mauve rounded square; selected = mauve outline;
  Sat/Sun names pink; small dots for events; **events card to the right** listing the
  selected day's events (or "No events"). Under each day number the Linux version shows the
  **Julian calendar date** (Gregorian − 13 days for 1900–2099) and holiday names.
- **System tab**: five tall **vertical pill gauges** that fill from the bottom with a gradient:
  CPU (mauve, sub: temperature), GPU (green, NVIDIA RTX 2060, sub: temperature),
  RAM (blue, sub: "5.0 GiB / 31.2 GiB"), Wi-Fi (teal, signal strength %, sub: network name),
  Battery (yellow, charge %, sub: Charging / On battery / Full). Percent text at the top of the
  pill, icon at the bottom; both flip to dark exactly where the liquid reaches them.
  Below: a card with two columns: Swap, Disk (bars), Network ↓/↑ rate, Uptime.
- **GitHub tab**: card of the 6 most recently pushed repos (lock icon if private, language dot,
  "pushed X ago", local sync badge ↑ unpushed / ● uncommitted / ↓ behind / ✓); **hovering a row
  selects it**, clicking opens it in the browser. Bottom card for the selected repo: local sync
  sentence + **Push** button (only when there are unpushed commits), last 3 commits (click opens),
  quick actions: New repo, Profile, Site (`<login>.github.io`), Copy clone URL.

## Visual spec

Colors: Catppuccin **Mocha**, copy `clock-hub/contents/ui/mocha.js` (all hex values are there).
Sheet background `mantle #181825`, cards `base #1e1e2e` with `surface0 #313244` 1px border,
outline `surface1 #45475a`, text `text #cdd6f4`, **accent = grey `subtext0 #a6adc8`**
(`Mocha.accent`; the user switched from mauve to grey, so wherever this doc says "mauve", use the accent).
Load colors: accent → peach `#fab387` above 65% → red `#f38ba8` above 85%. For battery and
signal it's inverted: peach below 30%, red below 15%.

Shape (the user cares about this a lot):
- The sheet is **grounded to the top screen edge**, horizontally centered, flush (y = 0).
- Its two **top corners flare outward into the screen edge** like a water meniscus: a cubic
  curve from (0,0) to (f,f) with controls (0.6f, 0) and (f, 0.4f), where flare f = 28px; mirrored
  on the right. The outline is drawn on the sides and bottom only (open along the top edge).
- Bottom corners are **concentric with the inner cards**: outer radius = card radius + padding.
- Sizes on Linux: body 610 × 405 px (+ 2 × 28 px flares = 666 px window), padding 16 px,
  card radius ≈ 14 px → bottom radius ≈ 30 px. Pill gauges ≈ 61 px wide, fully rounded.
  Font: Inter (bold for most labels). Kirigami's grid unit was ≈ 18 px; match the screenshots.

## Linux → Windows mapping

| Piece | Linux implementation | Windows suggestion |
|---|---|---|
| Window | PySide6 + QML, LayerShell anchored top, overlay layer | Same PySide6/QML: frameless, `Qt.Tool`, always-on-top, translucent window at top-center, y=0 (check where the taskbar is) |
| Hotkey | kglobalaccel over D-Bus | `RegisterHotKey` via `ctypes` (or the `keyboard` package) |
| Open/close from outside | D-Bus `local.searchbar` | local socket or `QLocalServer` (only if needed) |
| Clock pill in taskbar | Plasma widget | Taskbar clock can't be replaced; hotkey only, or ask the user |
| Calendar data | Plasma calendar backend + plugins | Pure Python/QML: month math; Julian = date − 13 days; holidays via `holidays` package; moon phases optional |
| CPU / RAM / swap / disk / net / uptime | ksystemstats `Sensors.Sensor` | `psutil` (net rate = delta of `net_io_counters` per second) |
| GPU usage/temp | ksystemstats `gpu/gpu0` | NVIDIA: `nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits` or `pynvml` |
| CPU temperature | ksystemstats | Hard on Windows without admin/LibreHardwareMonitor; hide the sub-label if unavailable |
| Wi-Fi signal + name | ksystemstats `network/<if>/signal` | parse `netsh wlan show interfaces` (Signal, SSID) |
| Battery | Plasma powermanagement engine | `psutil.sensors_battery()` |
| GitHub | `gh api graphql` + `git` via QProcess | Same; works on Windows once `gh auth login` is done. Scan `%USERPROFILE%` for clones |
| Icons | KDE `*-symbolic` icons via Kirigami | Bundle SVGs (e.g. Lucide/Material, recolor) or a symbol font; no Kirigami |
| Autostart | `~/.config/autostart` | Shortcut in `shell:startup` running `pythonw` (no console window) |
| Settings | QSettings | QSettings works unchanged |

## Reusable vs. Linux-only code

- **Reusable with small edits**: `searchbar/GitHubTab.qml` and the `GitHub` class in
  `searchbar/searchbar.py` (swap Kirigami icons/fonts); `PillGauge.qml`, `StatRow.qml`,
  `TabSwitcher.qml`, `NavButton.qml` (replace `org.kde.kirigami` / `org.kde.plasma.components`
  with plain `QtQuick` + your own icon item); the Shape/meniscus code in `searchbar/ClockSheet.qml`.
- **Linux-only, rewrite**: `CalendarTab.qml` (Plasma calendar backend), `StatsTab.qml`
  (ksysguard sensors, Plasma5Support), LayerShell, D-Bus, kglobalaccel, `widget-check.sh`.

## Ask the user before building

1. Which hotkey (Win+C is taken on Windows 11)?
2. Should there be anything clickable on screen to open it (the taskbar clock can't be replaced)?
3. Where is their taskbar (bottom is default; the sheet assumes the top edge is free)?
4. Holidays: which country?

## Workflow tips learned on Linux

- Verify visually: take screenshots and compare against `docs/screenshots/` before reporting.
- The user tests real clicks and keys; Claude can't, so say so.
- Keep it simple; the user explicitly doesn't want over-engineering.
