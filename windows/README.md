# Dropdeck for Windows

A deck of pages that drops down from the top edge of your screen: a dashboard, now playing with
media controls and lyrics, a calendar with your own events, reminders and school deadlines, live
system stats, quick notes, and your GitHub work, with the weather beside the clock. Press a
hotkey, take a look, press Esc.

![Dashboard](docs/dashboard.png)

| | |
|---|---|
| ![Media page with synced lyrics](docs/media.png) | ![Calendar with school deadlines](docs/calendar.png) |
| ![Notes page with a picture](docs/notes.png) | ![Weather beside the clock, next hours](docs/weather.png) |
| ![System page](docs/system.png) | ![Settings with the colour wheel](docs/settings.png) |
| ![Dragging a tab to reorder pages in customize mode](docs/customize.png) | ![Settings: school calendar and weather](docs/settings-extras.png) |

*Screenshots use sample data.*

## Install

1. Download `Dropdeck-Setup-<version>.exe` from the
   [latest release](https://github.com/Tejlilboy/dropdeck/releases/latest).
2. Run it. It installs just for your account (no admin), to `%LOCALAPPDATA%\Programs\Dropdeck`.
   - Windows may show **"Windows protected your PC"** because the installer isn't code-signed.
     Click **More info** → **Run anyway**.
3. Press **Win+Alt+C**, or click the small clock at the top-center of your desktop.

Needs Windows 10 (1809) or Windows 11, 64-bit. Nothing else to install.

## Using it

- **Win+Alt+C** opens and closes the deck over anything, fullscreen apps included. **Esc** or
  clicking elsewhere closes it.
- **Left/Right**, **Ctrl+Tab** or **1–6** switch pages; it remembers the last one. Each page has
  its own size, and the deck glides between them. Clicks beside the deck go to the apps below.
- **The pill:** a small clock at the top-center of the desktop. Click it to open the deck. With
  **Auto hide** on (the default) it slides away after 10 s without the mouse nearby and whenever
  a maximized or fullscreen window covers that spot; move the mouse to the top-center to bring
  it back. With Auto hide off it stays on screen, over maximized windows too, and hides only
  while a fullscreen or borderless-fullscreen app is in front.
- **Weather** (optional): set your city in Settings and the deck shows the temperature, the
  conditions and today's high/low to the right of the clock, on every page with room for it
  (just the temperature on narrower pages). Click it for the next 12 hours.
- **Start menu → Dropdeck** also opens it.

### Pages

1. **Dashboard:** a synopsis of everything: now playing with play/pause and skip, today's events
   and school deadlines (or the next one coming up), CPU/GPU/RAM/VRAM, and repositories that
   need pushing. Cards for pages you've switched off are left out. Click a card
   to open its page.
2. **Media:** whatever is playing in Windows' media controls: YouTube or YouTube Music in your
   browser, Spotify, and so on. Cover art, title and artist, a progress bar you can click to seek,
   play/pause, previous/next, and volume sliders for the playing app and the whole system (click
   the speaker to mute). When several apps are playing, pick one at the top. While the next song
   loads after a skip, a placeholder of the player shows instead of "Nothing playing". When
   nothing is playing, the play button reopens YouTube Music in the browser you last played music in (so
   you're signed in) and resumes the song it had loaded; **Play liked music** starts your liked
   songs instead, and a non-browser player like Spotify gets an Open button. Browsers won't let a
   new tab start sound by itself, so Dropdeck presses play once in that tab: only if YouTube
   Music is the window in front, after it has loaded, and not if something is already playing.
   **Lyrics** (optional, off until you turn them on): time-synced lyrics scroll under the title,
   with the current line highlighted, from [LRCLIB](https://lrclib.net). Songs without synced
   timings show plain lyrics you can scroll. See [Privacy](#privacy).
3. **Calendar:** month view with week numbers and day-of-year, public holidays for your country,
  and your own events. Click a day to add one: title, time or all-day, description and a Windows
  reminder (5 min to 1 day before). Reminders show as normal Windows notifications; ones missed
  while the PC was off still fire if they're less than an hour late.
  **School deadlines** (optional): paste your Brightspace calendar link in Settings and every
  assignment, quiz and exam shows up here and on the Dashboard, with a dot in the **School**
  colour on each day something is due (change it under Colours). Tick a deadline off in the day
  list once it's done and its dot goes away. See [Privacy](#privacy).
4. **System:** CPU, GPU and video memory (from Windows performance counters), RAM, swap, disk,
  network, uptime, and Wi-Fi and battery on machines that have them.
5. **Notes:** a scratch pad for quick notes. Type and press Enter, or copy something anywhere and
  click **Paste** to keep it: text or a picture (a screenshot, a copied image, or image files
  copied in File Explorer). Ctrl+V in the note box and dragging image files onto the page work
  too. Click a text note to edit it, or a picture to open it full size; copy it back or delete it
  with the buttons beside it. Newest first.
6. **GitHub:** your recently pushed repositories, latest commits, and which local copies have
  unpushed or uncommitted work, with a one-click Push. See [Privacy](#privacy).

### Setting up the extras

Everything below is optional and off until you set it up. Open **Settings** with the gear next to
the page tabs.

![Settings: school calendar and weather](docs/settings-extras.png)

**School deadlines (Brightspace)**
1. In Brightspace, open **Calendar**, then **Subscribe** (it may sit under the calendar's
   settings or "⋯" menu, depending on your school). Choose to include all your courses.
2. Copy the link it shows (it starts with `webcal://` or `https://`). Treat it like a password.
3. In Dropdeck: **Settings → School calendar**, paste it, click **Save**. It shows how many
   deadlines are ahead and when it last synced.
4. On the Calendar page, days with something due get a dot in the **School** colour. Pick a day
   to see what's due, with the time and course; tick the box once you've handed it in and the
   dot goes away (ticks are kept on your PC only). Change the dot colour under **Colours → School**.

Dropdeck re-downloads the calendar every hour while it runs; **Refresh** fetches it right away,
**Remove** forgets the link and the downloaded deadlines.

**Weather**
1. **Settings → Weather**: type your city and click **Save**. If it picks the wrong place, add
   the country or state: `Paris, France`, `Springfield, Illinois`.
2. Choose **°C** or **°F**.
3. The temperature, conditions and today's high/low appear to the right of the clock. Click
   them for the next 12 hours. On narrow pages only the temperature shows (or nothing, if the
   tabs need the room); widen the page in customize mode to bring it back.

**Lyrics**
- On the Media page click **Show lyrics** (or **Settings → Lyrics → On**). Lyrics that have
  timings scroll with the song and the current line is bold; others show as plain text you can
  scroll. **Clear** deletes the saved lyrics; **Off** stops looking them up.

**Notes, with pictures**
- **Text:** type in the box at the top and press Enter (Shift+Enter for a new line).
- **From the clipboard:** copy text, a screenshot (Win+Shift+S), an image from a web page, or
  image files in File Explorer, then click **Paste** (or press Ctrl+V in the box).
- **Drag and drop:** drag image files from File Explorer onto the Notes page.
- Click a text note to edit it (Enter saves, Esc too); click a picture to open it full size.
  The copy button puts the note (or picture) back on the clipboard.

**Your pages, your order**
- **Settings → Pages:** click a page to switch it off or on. The number on each one is its place
  in the deck (keys 1–6 follow it). A page you switch back on goes to the end.
- To reorder: **Settings → Customize → On**, close settings, then drag a tab sideways in the tab
  bar and let go. In the same mode you can drag the deck's left, right or bottom edge to resize
  the page you're on. Turn Customize off when you're done.

**Your colours**
- Pick a preset (**Neutral**, **Black**, **Light**) or click any colour circle for a colour
  wheel. Whatever you change is saved as **Custom**, so you can try a preset and click
  **Custom** to get your own colours back.

### Settings

The gear next to the page tabs:

- hotkey (any of Win/Ctrl/Alt/Shift plus a letter, digit or F1–F12)
- 12 or 24-hour clock
- holiday country (26 countries, or none)
- lyrics: on/off, and clear the saved lyrics
- pages: switch any page on or off (at least one stays on); one you switch on goes last
- GitHub: revoke access
- school calendar: paste your Brightspace calendar link, refresh or remove it
- weather: your city, °C or °F, or remove it
- auto hide: whether the clock pill slides away, or stays on screen (except for fullscreen apps)
- customize: when on, close settings and drag the deck's left, right or bottom edge (or a
  bottom corner) to resize it, or drag a tab sideways to change the page order. Each page keeps
  its own size; **Reset sizes** goes back to the defaults
- colours: Neutral, Black and Light presets, plus **Custom**, which keeps your own colours from
  the last time you changed one (so you can try a preset and come back), or click any colour circle for a colour
  wheel (hue and saturation on the wheel, brightness on the bar) or type a hex code
- start with Windows, and Quit

## Privacy

- Everything stays on your PC: events in `%LOCALAPPDATA%\Dropdeck`, settings in
  `HKCU\Software\Dropdeck`. There's no telemetry, and nothing is sent anywhere unless you turn
  on lyrics, the GitHub page, the school calendar or weather.
- The Media page reads the same now-playing info Windows shows in its own media controls, only
  while the deck is open on the Dashboard or Media page, and keeps none of it.
- **School calendar:** nothing is fetched until you paste a link. In Brightspace open
  **Calendar → Subscribe** and copy the link it shows. Treat that link like a password: anyone
  who has it can read your course calendar. Dropdeck stores it encrypted with your Windows
  account (DPAPI) and only ever sends it to your school's Brightspace, once an hour while
  Dropdeck runs, to download the calendar. Deadlines are kept in
  `%LOCALAPPDATA%\Dropdeck\school.json`; **Remove** deletes the link and that file.
- **Weather:** nothing is fetched until you type a city in Settings. Dropdeck then looks it up
  once with [Open-Meteo](https://open-meteo.com)'s free geocoding and from then on sends only its
  coordinates, rounded to about 1 km, to Open-Meteo's forecast service: at launch, and when you
  open the deck if the last update is over 30 minutes old. The last forecast is kept in
  `%LOCALAPPDATA%\Dropdeck\weather.json`; **Remove** deletes it and the city.
- Notes are kept in `%LOCALAPPDATA%\Dropdeck\notes.json` (pictures in the `notes` folder next to
  it; very large ones are scaled down to 2560 px) and never leave your PC.
- **Lyrics ask first.** Until you turn them on (the **Show lyrics** button on the Media page, or
  Settings → Lyrics), nothing is sent. After that, for each new song Dropdeck sends its title,
  artist, album and length to [lrclib.net](https://lrclib.net), a free, open lyrics database, and
  nothing else. Results are kept in `%LOCALAPPDATA%\Dropdeck\lyrics.db` so a song is only
  looked up once: at most 1,000 songs (about 5 MB), and any song you haven't played for 30 days
  is removed. **Settings → Lyrics → Clear** empties it; **Off** stops all lookups.
- **The GitHub page asks first.** Until you click **Allow**, Dropdeck doesn't run GitHub CLI,
  doesn't read any existing GitHub sign-in, and doesn't look through your folders. After you
  allow it:
  - it uses [GitHub CLI](https://cli.github.com) (GitHub's official tool) to read your
    repositories. If GitHub CLI isn't installed or signed in, the page walks you through it:
    install with one click, then sign in with your browser using a one-time code. Your password
    never goes through Dropdeck.
  - it looks for local copies of your repositories in your user folder (and your WSL home, if you
    use WSL) to show their sync status.
  - **Settings → Revoke** takes access back and deletes the cached GitHub data. To cut GitHub CLI
    off entirely, revoke "GitHub CLI" at GitHub → Settings → Applications.

## Uninstall

**Settings → Apps → Installed apps → Dropdeck → Uninstall.** It removes the app, the startup
entry, your settings (including the school calendar link and weather city) and the caches, and
asks whether to delete your calendar events and notes too.

## Building from source

The app is Python + Qt Quick (PySide6): `dropdeck.py` (Windows integration: hotkey, pill
visibility, stats, media sessions and volume, lyrics, events and reminders, school feed, notes,
weather, GitHub, settings, theme) and
`qml/` (the UI; one `*Tab.qml` per page, widths and order in `Sheet.qml`).

**Installer:** needs [uv](https://docs.astral.sh/uv/) and
[Inno Setup 6](https://jrsoftware.org/isinfo.php) (`winget install JRSoftware.InnoSetup`).

```powershell
powershell -ExecutionPolicy Bypass -File windows\packaging\build.ps1    # -ExeOnly skips the installer
```

It freezes the app with PyInstaller (no Python needed on the target PC), adds the license files,
and writes `Dropdeck-Setup-<version>.exe` to `%LOCALAPPDATA%\dropdeck-build\out`. Bump
`APP_VERSION` in `dropdeck.py` for a new version.

**Running from source while developing:** create a venv with a regular Windows CPython 3.11+
(not MSYS2's) at `%LOCALAPPDATA%\Dropdeck\venv` and install `requirements.txt`. Then
`install.ps1` copies `windows/` to `%LOCALAPPDATA%\Dropdeck\app` and starts it from there.
(If your checkout lives in WSL, running straight from `\\wsl.localhost` would keep the WSL VM
awake.)

```powershell
powershell -ExecutionPolicy Bypass -File windows\install.ps1            # copy + (re)start; rerun after changes
powershell -ExecutionPolicy Bypass -File windows\install.ps1 -Startup   # also start at login
powershell -ExecutionPolicy Bypass -File windows\uninstall.ps1          # remove the dev copy (-KeepEvents keeps events)
```

**Command line** (installed: `Dropdeck.exe`; from source: `pythonw dropdeck.py`):
`--toggle`, `--open <page>` (its position in your page order, from 0; by default 0 Dashboard,
1 Media, 2 Calendar, 3 System, 4 Notes, 5 GitHub), `--close`,
`--quit`, `--autostart on|off`, `--selftest <file.json>` (checks the media and volume libraries load).

Other notes:
- Startup problems are written to `%LOCALAPPDATA%\Dropdeck\status.txt` ("OK" when fine).
- Fonts: drop `.ttf`/`.otf` files (e.g. Inter) into `windows/fonts/` to use them instead of
  Segoe UI Variable.
- `DROPDECK_IGNORE_WSL_GH=1` makes the app ignore GitHub CLI inside WSL, to test the GitHub setup
  guide on a machine that already has it.
- CPU/GPU temperatures aren't shown: Windows doesn't expose them without extra drivers.

## License

MIT; see [`../LICENSE`](../LICENSE). Bundled components keep their own licenses; see
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md).
