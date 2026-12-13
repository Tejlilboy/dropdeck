# Change log

Newest first. Each entry: what changed, why, and anything left open.
Entries for the Windows port are prefixed **[Windows]**.

## 2026-12-13: [Windows] README screenshots for 0.6; Dashboard deadline column

- New screenshots in `windows/docs` (dashboard, media with lyrics, calendar with deadlines, notes,
  weather popup, system, settings, tab dragging, settings for school/weather), rendered offscreen
  from sample data only: made-up song and lyrics, sample deadlines/notes/city, fake stats.
- Fix: on the Dashboard's Today card, "Due 11:59 PM" ran into the deadline's title; the time
  column widens to 90 px when a deadline is listed. (In the next build; v0.6.0 has the old one.)

## 2026-12-13: [Windows] v0.6.0: School deadlines, Notes page, page switches

- School deadlines from Brightspace. The official API needs an app registered by the school's
  admin, so Dropdeck uses the per-user iCal link from Brightspace's Calendar → Subscribe instead.
  `School` (dropdeck.py) stores the link DPAPI-encrypted (`school/feed`, CryptProtectData via
  ctypes, no new dependency), turns webcal:// into https://, fetches it with QtNetwork 5 s after
  start and then hourly (20 s timeout), and parses it with a small `parse_ics` (line folding,
  escapes, VALUE=DATE, UTC and TZID times converted to local; LOCATION becomes the course).
  Clear errors for no connection, HTTP errors and a link that returns a web page instead of a
  calendar. Deadlines (up to 120 days back) and ticked-off uids go to `school.json`.
- Calendar merges school items as kind "school": a dot in the new theme colour **School**
  (`#e0a458` in every preset, so preset detection still works), "Due 11:59 PM · COURSE" in the
  day list with a checkbox; ticked items get struck through and lose their dot. The Dashboard's
  today/upcoming list shows them too, minus the ticked ones.
- Notes page (before GitHub): `Notes` keeps `notes.json`, newest first; type + Enter or
  **Paste** from the clipboard; click to edit inline (empty deletes); copy and delete buttons.
- Every page can be switched off in Settings → Pages. `pageOrder` keeps the pages that are on in
  the order they were switched on (a page switched on goes last; the chips show the numbers);
  the old `showGitHub` setting migrates to the default order minus GitHub. At least one stays on.
  Tabs, keys 1–6 and `--open` follow that order; switching a page on or off keeps you on the
  page you were looking at.
  Dashboard cards follow the switches (an odd last card spans both columns).
- Uninstaller: always deletes `school.json`; asks about events and notes together.
- Customize mode: drag a tab sideways to reorder pages (`TabSwitcher.reorderable`; the others
  slide aside while it moves, `AppSettings.movePage` saves the order on release; a plain click
  still switches pages).
- Colours: Catppuccin preset replaced by **Custom**: any colour edit that doesn't match a preset
  saves the six colours to `color/custom`, and Custom brings them back. Colours that matched no
  preset at first start (e.g. the old Catppuccin) become the Custom set.
- Tried Qt Quick's software renderer to save memory (idle 245 → 108 MB, 3,170 → 500 handles:
  most of the cost is the GPU driver, loaded once per window). Reverted: on the real desktop the
  deck never appeared (the translucent, masked window doesn't present with the software
  backend); offscreen test renders hid this. Kept: Wi-Fi status (a `netsh` launch) is checked
  every 30 s instead of 5 s while not on Wi-Fi.
- Weather beside the clock: `Weather` (dropdeck.py) uses Open-Meteo (free, no key). Opt-in:
  a city typed in Settings is looked up once (geocoding; "City, Country" prefers that country),
  coordinates rounded to 2 decimals. Forecast fetched at launch and on deck open if older than
  30 min (no timer); cached in weather.json; °C/°F (default °F for US-style countries, from the
  holiday country). `WeatherBadge.qml` in the header: icon + temperature on the clock's line,
  conditions + high/low on the date's line, centred in the gap before the tabs; compact or hidden when the header is narrow (the
  Media page at its default width has no room). Click: next 12 h every 2 h in the place's own
  time zone. Outline icons (sun/moon/cloud/rain/snow/storm/fog) in the theme's grey.
- Notes take pictures: Paste / Ctrl+V / dropping image files. Saved in `notes\` next to
  notes.json, PNG (screenshots) or JPEG 90 for big photos without transparency, scaled to at most
  2560 px; the list decodes them at 300 px high. Clipboard order: image files from Explorer, then
  text, then a picture (so text copied from Word, which also carries a picture, stays text).
  Click a picture to open it in the default viewer; copy puts the image back on the clipboard;
  delete removes the file.
- Skipping a song: browsers drop their media session for a moment between songs, which flashed
  the "Nothing playing" screen. `Media` now reports `switching` for up to 5 s (MEDIA_GAP_S)
  after a session disappears; the Media page and the Dashboard card show a pulsing placeholder
  of the player instead, and "Nothing playing" only if nothing comes back.
- Synced lyrics: the current line sits a third of the way down instead of just below the middle
  (one earlier line above, room below for lines that wrap).
- Fix: the tick-off box in the day list was 2 px outside the list and lost its left edge.
- Tested offscreen against a local fake feed (28 checks, plus 13 for tab dragging and Custom colours: encryption round trip, UTC/TZID/all-day
  dates, folding, tick-off, notes, page switches and order, migration, remove); no QML warnings. Not yet tried against
  a real Brightspace link.

## 2026-12-13: [Windows] v0.5.0: Lyrics on the Media page (LRCLIB, opt-in)

- `Lyrics` (dropdeck.py) watches the Media state; when the track changes (after 1.2 s, so skipping
  through tracks doesn't fire a request each) it asks lrclib.net: `/api/get` with title, artist,
  album and duration when all four are known, else `/api/search` with cleaned-up candidates
  ("Artist - Song (Official Video)" on an "…VEVO" / "… - Topic" channel becomes Song + Artist),
  picking the closest duration (within 4 s) and preferring synced lyrics. QtNetwork, no new
  dependency; User-Agent names the app and repo, as LRCLIB asks.
- Opt-in like GitHub: `lyricsAllowed` (default off) + `lyricsAsked`; a **Show lyrics** chip opens
  a consent card that says exactly what is sent. Settings: On/Off and Clear (N songs).
- Cache: `%LOCALAPPDATA%\Dropdeck\lyrics.db` (SQLite, so a play only updates one row). Max 1,000
  songs, least recently played go first; unplayed for 30 days removed; "not found" re-checked
  after 7 days. Pruned on open, after each new song and once a day while running.
- UI: synced lines in a ListView (current line centred and bold, the rest fade), position clock
  200 ms while synced; plain lyrics scroll; faded edges. With lyrics on, play/skip and the
  progress bar move to one compact row under the cover and title, so the lyrics get the height
  beside the cover (at least 3 lines: previous, current, next, even at the default 405 px).
  The Media page's default height also grows to 470 with lyrics on (custom sizes still win).
- `--selftest` also reports the TLS backends (lyrics need HTTPS in the frozen build).
- Empty Media page: Play reopens YouTube Music (home page, which restores the last song paused)
  in the browser that last played media (path remembered from the running process, so you're
  signed in; default browser otherwise); "Play liked music" (`watch?list=LM`) and "Open <app>"
  (last non-browser player, e.g. Spotify) beside it. Browsers block sound in a new tab until a
  real key press or click, so `_resume_step` presses Space (YouTube Music's play/pause key):
  only with that browser's "YouTube Music" window in front, 3 s after it appears (the restored
  song loads after the page), and only if a media read taken after that says nothing plays;
  re-checks 2 s after each press, at most 3 presses, gives up after 25 s. (First version pressed
  once after 2.5 s with a stale read: it paused autoplaying liked music and was too early for
  the restored song.)
- Fix: the cover could stay on the previous song. Browsers update the title before the artwork,
  and the cover was read only once per title change; now it is re-read every poll for 8 s after a
  track change and swapped when it differs.

## 2026-12-12: [Windows] v0.4.1: Auto hide is about the pill, not the deck

- v0.4.0 misread the request: Auto hide was meant for the clock pill. The deck closes on
  click-away again, whatever the setting (the fullscreen hide/restore of the deck is removed).
- Auto hide on (default): the pill behaves as before (slides away when idle or covered).
  Off: the pill stays, also over maximized windows, and hides only while a fullscreen /
  borderless-fullscreen window other than ours is in front (`fullscreenActive`, same poll).
- Kept from v0.4.0: the input region (clicks beside the deck reach the apps below), customize
  size and the colour wheel.

## 2026-12-12: [Windows] v0.4.0: Auto hide setting, resizable pages, colour wheel

- Auto hide (setting, default on = old behaviour). Off: the deck ignores losing focus and stays
  until the hotkey/Esc. Bridge polls the foreground window (the existing 250 ms pill poll) and
  reports `fullscreenActive` when a window other than ours covers the whole primary screen;
  Main.qml then hides the deck and reopens it (without taking focus) when the app leaves. Our own
  window in front counts as "not fullscreen", so clicking back into a game after opening the deck
  over it hides it again. Hotkey/close clears the pending restore.
- The sheet window now has an input region (`QWindow.setMask`, one rectangle around the body and
  flare, + 6 px for the resize grip): clicks in the transparent margins reach the apps below.
  While a size glides the region covers both sizes and shrinks when the glide ends, so it isn't
  reset every frame.
- Customize size (setting): edge/corner handles (left, right, bottom, bottom corners) with a size
  readout; side edges move symmetrically since the deck is centred. Sizes per page in
  `Deck/pageSizes` (JSON), clamped to 480x320 .. screen (max 1600x1000); Reset sizes clears
  them. Height now glides like width. The native window is resized only when the largest page
  changes, or to the maximum while customize mode is on, so dragging never resizes it.
- Colour wheel (ColorPicker.qml): hue = ConicalGradient, saturation = white RadialGradient,
  brightness = black overlay + bar (exact HSV, all QtQuick.Shapes, no shaders). Applies live,
  throttled to one theme write per 60 ms; Esc/Enter/Done close it.
- Not testable offscreen: the input region and real fullscreen detection; check on the desktop.

## 2026-12-11: [Windows] v0.3.0: Dashboard and Media pages, per-page widths

- Pages are now 1 Dashboard, 2 Media, 3 Calendar, 4 System, 5 GitHub (keys 1–5 jump to them;
  `--open` indices changed to match; the remembered page restarts at Dashboard).
- Media: Windows' media sessions (GlobalSystemMediaTransportControls via PyWinRT) for browsers
  (YouTube / YouTube Music), Spotify etc.: cover art (rounded by painting the corners, no shader
  effects), title/artist/album, progress interpolated between updates and click-to-seek,
  play/pause/prev/next, app volume (the session's process via pycaw) and system volume + mute.
  WinRT runs on its own asyncio thread so it never touches the Qt thread's COM apartment; polls
  1 Hz only while Dashboard or Media is on screen.
- Dashboard: cards for now playing (with controls), today / next event, CPU/GPU/RAM/VRAM, and
  GitHub. The GitHub card only reads the cache (`cachedLocal`, `cacheAge`), never runs gh or
  wakes WSL. Click a card to open its page.
- Each page has a width (720/540/610/590/650; 640 minimum while settings are open). The window
  stays at the widest size and the body glides (320 ms); clicks in the transparent margins close
  the deck. Tabs are icons; the selected one expands to show its name.
- Stats/media sampling is controlled by Sheet.qml (one place) instead of each page.
- `--selftest <file>` checks that the media and volume libraries load (used on the frozen build).
## 2026-12-09: Public: repo renamed to Tejlilboy/dropdeck, v0.2.0 released

- Repo renamed `kde-desktop-widgets` → `dropdeck` (GitHub redirects the old URL) and made public
  after a privacy audit, with the user's go-ahead on each finding:
  - history rewritten (`git filter-branch`, same messages and files) so every commit uses the
    GitHub noreply address; both clones should commit with
    `119910716+Tejlilboy@users.noreply.github.com` from now on (set in the WSL clone's config).
  - personal network details removed from every version of the Linux system screenshot.
  - the two plasmoids' metadata licenses changed from the template's GPL-2.0+ to MIT.
- Release v0.2.0 (`Dropdeck-Setup-0.2.0.exe`) published; the build was checked for personal paths
  (PyInstaller records relative paths only).
- Other clones made before the rewrite (the Linux machine) must re-sync: `git fetch` then
  `git reset --hard origin/main` (after saving any unpushed work, e.g. with `git format-patch`).
## 2026-12-09: [Windows] MIT license, notices, READMEs, release prep

- Repo-wide MIT `LICENSE` (holder: Tejlilboy) and `THIRD-PARTY-NOTICES.md`: Qt/PySide6 are
  LGPL-3.0 (shipped as separate replaceable DLLs), plus Python, psutil, holidays, dateutil,
  tzdata, Lucide (ISC), Catppuccin (MIT); Garuda logo excluded. `build.ps1` now puts these, the
  GPL/LGPL texts (`windows/packaging/licenses/`) and each package's license file into the app's
  `licenses` folder.
- New root README (Dropdeck front page; Linux table kept as it was) and a user-facing
  `windows/README.md` (install, pages, settings, privacy, uninstall, build). Clean screenshots in
  `windows/docs/`.
- Privacy audit before going public: the built exe/installer contain no personal paths (PyInstaller
  records relative paths only). The open items it found were resolved before publishing (see above).
## 2026-12-09: [Windows] Renamed to Dropdeck (v0.2.0)

- User picked "Dropdeck" (a deck of pages that drops down; more pages planned for their
  workflow). `windows/clocksheet.py` is now `windows/dropdeck.py`; exe `Dropdeck.exe`, installer
  `Dropdeck-Setup-<ver>.exe`, Start menu "Dropdeck", toast/AUMID and single-instance name
  `Dropdeck`, logon task "Dropdeck", data `%LOCALAPPDATA%\Dropdeck`, settings
  `HKCU\Software\Dropdeck\Dropdeck`, test switch `DROPDECK_IGNORE_WSL_GH`.
- Upgrading from Clock Sheet 0.1.x: same installer AppId (so it upgrades), new folder
  (`UsePreviousAppDir=no`); the installer quits the old exe and deletes its folder and shortcuts.
  On first launch the app moves the old data folder and settings (`ClockSheet/lastTab` →
  `Deck/lastTab`), removes the old registry keys, and re-registers the logon task under the new
  name if the old one existed. Tested against throwaway copies, not the real install.
- Linux side (`clock-hub/`) not renamed; that's the user's call.
## 2026-12-09: [Windows] v0.1.1: GitHub asks permission first, guided setup

- User flagged that quietly using an existing GitHub CLI sign-in is a privacy problem. Now nothing
  touches gh, its sign-in, or the folder scan until the user clicks Allow on the GitHub tab
  (setting `githubAllowed`, enforced in the Python GitHub class, not just the UI). Settings has
  Revoke, which also deletes the cached GitHub data. The first run no longer probes for gh; the
  tab is shown and starts at the permission screen.
- Guided setup in the tab: 1 Allow, 2 Install GitHub CLI (winget, GitHub.cli), 3 Sign in
  (`gh auth login --web`: the one-time code is shown, copied, the device page opens, and a toast
  confirms). gh installed after the app started is found through the registry PATH.
- Test switch: `CLOCKSHEET_IGNORE_WSL_GH=1` makes the app ignore the gh inside WSL, to walk
  through the setup on a machine that already has it.
## 2026-12-09: [Windows] Installer build (exe), start with Windows setting

- `windows/packaging/`: `build.ps1` (PyInstaller one-folder ClockSheet.exe, ~153 MB unpacked, then
  Inno Setup), `installer.iss` (per-user, no admin, Start menu, optional autostart, uninstaller
  that removes settings/toast id and asks about events), `make_icon.py` (generates the .ico).
- App: `APP_VERSION` 0.1.0; paths work when frozen; `--autostart on|off` CLI and a Start with
  Windows switch in settings (same "Clock sheet" logon task as install.ps1). Version shown in settings.
- Not published anywhere: no GitHub release yet; repo stays private.

## 2026-12-09: [Windows] Settings panel, colour themes, cleanup

- Gear next to the tabs opens a settings overlay (`SettingsPanel.qml`): hotkey (modifier chips
  + key; re-registers live, keeps the old one if the new one is taken), 12/24-hour clock,
  holiday country (`holidays` package; US still uses the built-in list), GitHub tab show/hide,
  colours, Quit. Stored in QSettings (`HKCU\Software\local\clocksheet`).
- Colours: five roles (background, cards, highlight, text, accent) with presets Neutral
  (default, the old #1c1c1c look), Catppuccin, Black and Light, or custom hex. Python derives
  the full grey ramp and exposes it to QML as `theme.*`, so `windows/qml/mocha.js` is an exact
  copy of `clock-hub/contents/ui/mocha.js` again (only the coloured accents come from it).
- GitHub tab: hidden by default when no `gh` is found; errors now say how to install / sign in.
- First run on a new machine shows a toast pointing at the hotkey and the gear.
- `uninstall.ps1` removes the app, logon task, toast id, settings and data (`-KeepEvents`).
- requirements: PySide6-Essentials instead of full PySide6 (venv 655 MB → 221 MB), + holidays.
- `Field`/`Chip` moved out of EventEditor into their own files for reuse.
## 2026-12-09: [Windows] Neutral greys around #1c1c1c

- User picked `#1c1c1c` (from a screenshot of their Windows UI) for the whole widget. The
  Windows copy of `mocha.js` now has neutral greys (crust #141414, mantle #1c1c1c, base #242424,
  surface0 #333333, surface1 #404040, surface2 #555555, overlay0 #6e6e6e, subtext0 #a8a8a8,
  subtext1 #c0c0c0, text #dcdcdc); colour accents unchanged. **Diverges from the Linux copy on
  purpose**: when syncing mocha.js from `clock-hub/`, keep these greys.
- Pill: `#1c1c1c` with a 1 px `#404040` outline on the sides/bottom (lighter on hover).
  Calendar hover tint made neutral too.

## 2026-12-09: [Windows] Fix flicker when the sheet opens

- User saw a quick up/down flicker before the slide-down. Two causes: the first frame after
  `show()` drew the content at its resting position before the animation moved it up, and
  Windows re-shows a hidden window with its last frame (the fully open sheet). Now `open()`
  puts the content above the edge before `show()`, and `close()` hides the content, waits
  60 ms so an empty frame is presented, then hides the window.

## 2026-12-09: [Windows] Own calendar events with Windows reminders

- Click the events card (or its +), or double-click a day, to add an event: title, all-day or
  start/end time (types "9", "930pm", "21:30"…), reminder (none/at start/5/15/30 min/1 h/1 day),
  description. Click one of your events to edit or delete it. Enter saves, Esc cancels.
- Stored in `%LOCALAPPDATA%\clocksheet\events.json`; blue dots/rows (holidays stay mauve/teal).
- Reminders are Windows toasts (reminder scenario, stays until dismissed) under the registered
  AppUserModelID `local.clocksheet` ("Clock sheet"), shown by a hidden PowerShell with the text
  passed in env vars. The app keeps one single-shot timer to the next reminder (re-checked at
  most every minute; none when there are no reminders). Reminders missed while the PC was off
  fire on start if under 1 h late. All-day events remind relative to 9:00 AM.
- Verified offscreen (QT_QPA_PLATFORM=offscreen + QT_QPA_FONTDIR) with a scratch events file;
  test toast ran without error. Not verified by me: typing, clicks, the toast's look.

## 2026-12-09: [Windows] Autostart via Task Scheduler

- After a reboot the Startup-folder shortcut didn't start the app (status.txt never rewritten;
  no Python crash). At that login the AMD driver reset the GPU several times (LiveKernelEvent
  141 / amdfendr, 13:16:05–13:16:59) right when Startup-folder items run.
- `install.ps1 -Startup` now registers a per-user logon task "Clock sheet" (20 s delay, restart
  up to 5× every minute, no time limit) and removes the shortcut. Verified with Start-ScheduledTask.
- A plain second start of `clocksheet.py` now does nothing (before it toggled the sheet), so a
  duplicate autostart can't pop the sheet open.

## 2026-12-09: [Windows] Flat pill

- User asked to drop the meniscus around the desktop pill: it's now just the grey tab, flush
  with the top edge (square top corners, 8 px rounded bottom ones, no black surround or gap).
  The sheet keeps its meniscus.

## 2026-12-09: [Windows] Grey highlights

- Active-tab capsule is surface1 with light text; today's cell is surface2 with light text;
  selected-day outline is overlay0. No mauve left in the sheet except event dots.

## 2026-12-09: [Windows] Text is black/grey/white only

- User: "black and grey only for any text, symbols are fine as is". All coloured text (header
  date, weekend names, "Today", gauge labels, repo names, sync sentence, hover colours, error)
  now uses Mocha text/subtext/overlay. Icons, dots, sync badges, gauge fills and the mauve
  highlights (tab capsule, today cell) are unchanged.
- Added a Startup-folder shortcut ("Clock sheet.lnk") after the user rebooted and it was gone.

## 2026-12-09: [Windows] Grey pill, pill auto-hide, much lighter footprint

- Pill is now black/grey (mantle tab, surface0 pill, light text; user: theme is black/grey/white).
- Pill slides up after 10 s without the mouse in the top-center zone; mouse there brings it back;
  it also shows for 10 s after the sheet closes. Win+Alt+C still opens the sheet.
- User said it was too heavy. Measured: app ~0.3% CPU / 153 MB, but the WSL VM (~1 GB) was kept
  awake because the app ran from `\\wsl.localhost` and scanned WSL at startup. Changes:
  `install.ps1` copies `windows/` to `%LOCALAPPDATA%\clocksheet\app` and runs it from there;
  no GitHub/WSL calls until the GitHub tab is visible (gh cache 5 min, scan reused for 1 min);
  sheet is created on demand by `Main.qml` and destroyed 30 s after closing; pill and sheet clocks
  tick once a minute instead of every second; foreground check finds own windows by process id.

## 2026-12-09: [Windows] First cut of the clock sheet port (`windows/`)

- Cloned into WSL (`~/Documents/projects/kde-desktop-widgets`); runs with Windows Python from
  `\\wsl.localhost\Ubuntu\...`. User's answers: hotkey **Win+Alt+C**; a clock pill at the
  top-center of the desktop that goes away under fullscreen/maximized apps (hotkey still opens
  the sheet over everything); taskbar at the bottom (auto-hide); **US** holidays.
- `windows/clocksheet.py` (PySide6, no Kirigami/Plasma): RegisterHotKey, single instance via
  QLocalServer (`--toggle/--open N/--close/--quit`), foreground-window poll that hides the pill,
  Stats (psutil + PDH performance counters for AMD GPU usage/VRAM), US holidays computed in
  Python, GitHub class from `searchbar.py` with `gh` run inside WSL when not on Windows and local
  clones scanned in both `%USERPROFILE%` and the WSL home.
- `windows/qml/`: ports of the shared components with plain QtQuick; `Icon.qml` draws Lucide
  line icons from inline SVG; `GroundedShape.qml` is the meniscus shape shared by the sheet and
  the pill; `CalendarTab.qml` rewritten without the Plasma calendar backend.
- This PC differs from the laptop: AMD RX 7800 XT (no nvidia-smi, no temperatures), wired
  Ethernet, no battery. System tab shows CPU, GPU, **VRAM** (new), RAM; Wi-Fi/Battery pills only
  when present.
- Python: only MSYS2's existed, so installed **uv** (user approved) and made a CPython 3.12 venv
  with PySide6 6.12 + psutil at `%LOCALAPPDATA%\clocksheet\venv`.
- Verified with screenshots: pill at top-center, all three tabs match the Linux reference.
  Header text heights are pinned because Segoe UI's taller line box cut off the 5th repo row.
  GPU showed ~75% at "idle": real, AMDRSServ (Radeon Software) keeps the video encoder busy.
- Not verified by me (needs real input): Win+Alt+C, clicking the pill, Esc/focus-loss close,
  arrow keys, Push button.
- Open: moon phases/solstices on the calendar (Linux had them via Plasma's astronomical plugin);
  autostart via `shell:startup`.
## 2026-12-09: Mauve removed everywhere (grey Mokka themes)

- `theme/greyify.py` copies each garuda-mokka theme into `~` under a new name and recolours purples
  (exact Catppuccin mauves -> subtext0/overlay1, any other violet -> same lightness in Mocha blue-grey;
  SVG, SVGZ, CSS, INI colour triples, PNG pixels). Then applies: Plasma theme `Mokka-Grey`, Kvantum
  `MokkaGrey`, colour scheme `MokkaGrey`, window borders `CatppuccinMocha-Grey` (also the top bar
  window-buttons applet), GTK `Catppuccin-Grey-Dark`, cursor `catppuccin-mocha-light-cursors`.
- Left alone on purpose: pinks, `#ff00ff` SVG layout markers, Konsole's ANSI magenta.
- Icons: Tela-circle-dracula had purple folders. User installed `tela-circle-icon-theme-grey`; the
  script switches to `Tela-circle-grey-dark` (now active, and checked by the health check).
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
