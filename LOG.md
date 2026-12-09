# Change log

Newest first. Each entry: what changed, why, and anything left open.

## 2026-12-09: Moved repo to ~/Documents/projects

- Renamed `~/Documents/test` → `~/Documents/projects` (user's request). Updated paths in
  `widget-check.sh`, `searchbar/searchbar.py`, and both autostart entries
  (`~/.config/autostart/local.searchbar.desktop`, `local.widget-check.desktop`).
- Verified: search bar restarted from the new path, status OK, `widget-check.sh --now` passes.
- Pending: push to a private GitHub repo (`kde-desktop-widgets`). Needs the user to run
  `sudo pacman -S github-cli` and `gh auth login` first (no gh, no SSH key on this machine).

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
- Push to a private GitHub repo for an off-machine backup.
- Search bar: size/position tweaks, web search, "Recent files" behaviour.
