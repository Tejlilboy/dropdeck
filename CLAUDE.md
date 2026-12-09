# Desktop customizations: notes for Claude

> **On Windows?** Read `PORTING-WINDOWS.md` first. Most of this file is Linux/KDE-specific;
> only the design rules, repo rules and `LOG.md` workflow apply there.

**At the start of every session: read `LOG.md`.** After making any change: add a dated entry
to `LOG.md` (what changed + why), run `./widget-check.sh --now`, and commit.

## System

Garuda Linux, KDE Plasma 6.8, **Wayland**, Qt 6.12, PySide6 (system package). Look-and-feel
"Mokka" = Catppuccin Mocha; KDE accent set to grey `#a6adc8` (was mauve). Laptop: NVIDIA RTX 2060 (`gpu/gpu0`) + Intel UHD
(`gpu/gpu1`), Wi-Fi `wlp0s20f3`, has a battery. Single top panel; no bottom panel.

## Pieces (see README.md for install locations)

- `greeting/`: Plasma widget (`local.greeting`) replacing the Window Title widget (applet 5, top-left).
  Shows the focused app's name; on the empty desktop shows a time-of-day greeting with the first name.
- `icons/garuda-grey.svg`: launcher (Kickoff, applet 3) icon, referenced by absolute path. Do not move it.
- `theme/greyify.py`: copies the garuda-mokka themes into `~` under grey names (Mokka-Grey, MokkaGrey,
  CatppuccinMocha-Grey, Catppuccin-Grey-Dark), recolours every purple to Mocha grey, and applies them.
  Never edit `/usr/share` themes; change the script and re-run it.
- `clock-hub/`: Plasma widget (`local.clockhub`) replacing the Digital Clock in the top panel
  (applet id 8, containment 2). Its click calls `local.searchbar.toggleClock` over D-Bus; if that
  returns anything but `true`, it opens its own built-in popup as a fallback.
  `CalendarTab`, `StatsTab`, `PillGauge`, `StatRow`, `TabSwitcher`, `NavButton`, `mocha.js` are
  **shared** with the clock sheet; keep them free of `Plasmoid` imports.
- `searchbar/`: one PySide6 process (autostarted) hosting two LayerShell windows:
  `Main.qml` (bottom search bar, KRunner results via `org.kde.milou` ResultsModel, Meta+Alt) and
  `ClockSheet.qml` (top sheet, Meta+C). Registers shortcuts with kglobalaccel via `gdbus`.
  Writes `~/.cache/searchbar-status.txt` ("OK" or QML errors) 5s after start.
  `GitHubTab.qml` (3rd sheet tab, sheet-only): recent repos (hover selects; local sync badge),
  selected repo's sync status + Push button, last 3 commits, quick actions (New repo, Profile,
  Site, Copy clone URL). Remote data: one `gh api graphql` call by the `GitHub` QObject
  (`bridge.github`, not on D-Bus), cached in `~/.cache/clocksheet-github.json`, refreshed on tab
  open (max every 5 min). Local clones: `scanLocal` walks `$HOME` (depth 4, skips hidden dirs)
  for origins `github.com/<login>/<repo>` and runs `git status -b` on every tab open.
  `searchbar/mocha.js` is a copy of `clock-hub/contents/ui/mocha.js`; keep them in sync.
- `widget-check.sh`: login health check (autostart). Notifies on breakage.
- Outside repo: Panel Colorizer preset `~/.config/panel-colorizer/presets/Mokka Carbon No Border/`
  (Mokka Carbon with widget borders off), used for the touchingWindow/maximized states.

## Design rules the user wants

- Catppuccin Mocha colors from `mocha.js` only. UI accent = `Mocha.accent` (currently grey
  `subtext0 #a6adc8`; was mauve until 2026-12-09). Never use `Mocha.mauve` directly.
  Load colors: accent, then peach >65%, then red >85%
  (`loadColor`); for battery/signal, invert (`levelColor`).
- Rounded shapes; **outer corners concentric with inner ones** (outer radius = inner radius + padding).
- Sheets are **grounded** to a screen edge, with meniscus "water tension" flares into the edge.
- Keep it simple; don't over-engineer. Verify visually with screenshots before reporting.
- Remote `origin` = https://github.com/Tejlilboy/kde-desktop-widgets. It **must stay private**:
  never change its visibility, never add another remote. Push only when the user asks.

## How to apply and test changes

- Clock Hub: `kpackagetool6 -t Plasma/Applet -u clock-hub` then
  `kquitapp6 plasmashell; kstart plasmashell`. Preview without the panel: `tools/preview-clockhub.sh <tab> <out.png>`.
- Search bar / clock sheet: kill with
  `for p in $(pgrep -f '^(/usr/bin/)?python3 .*searchbar\.py$'); do kill $p; done`, then
  `setsid nohup python3 searchbar/searchbar.py >/dev/null 2>&1 </dev/null &`.
  Open without keys: `qdbus6 local.searchbar / local.searchbar.query "text"` / `...toggleClock`.
  Fire a shortcut: `qdbus6 org.kde.kglobalaccel /component/searchbar org.kde.kglobalaccel.Component.invokeShortcut toggleClock`.
- Screenshot: `spectacle -b -n -f -o out.png` (full) or `-a` (active window); crop with PIL.
- I can't click or press keys; ask the user to test real clicks and key presses.

## Gotchas (learned the hard way)

- **Never `pkill -f` a pattern that appears in your own command line**: it kills the shell
  (exit 144). Use `pkill -x name` or the anchored `pgrep` above.
- **Edit `~/.config/plasma-org.kde.plasma.desktop-appletsrc` only with plasmashell stopped**
  (`kquitapp6 plasmashell`), or it gets overwritten. Back it up first.
- `Sensors.Sensor.updateInterval` is read-only; use `updateRateLimit`.
- PySide6 app: must call `app.setQuitLockEnabled(False)`, or KRunner/KIO jobs quit the app.
- PySide6 D-Bus slots don't show in introspection but are callable.
- LayerShell `margins` (QMargins) can't be set from QML; use transparent padding instead.
- Tinted Kirigami icons need `-symbolic` names + `isMask: true`; this icon theme lacks some
  (`view-calendar-symbolic` renders as a plain square).
- Layouts inherit max width from children: add `Layout.maximumWidth: Number.POSITIVE_INFINITY`
  where a column must stretch.
- Don't give an object the same id as a property it's passed into (`hub: hub` shadowing); hence `clockHub`.
- `plasmawindowed local.clockhub` shows only the compact view, and keeps its own `lastTab`; the
  preview script patches the *installed* copy, then reinstalls from source.
- Battery sensor id (`power/118`) isn't stable; battery comes from the P5Support
  `powermanagement` engine instead.
- Modifier-only shortcuts are stored as `<held modifier> | <released key>` (Meta+Alt = 285212707).
