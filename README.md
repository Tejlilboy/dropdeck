# Dropdeck

A deck of pages that drops down from the top edge of your screen. Press a hotkey, see a dashboard,
what's playing, your calendar and school deadlines, your PC's vitals, your notes, the weather and
your GitHub work, press Esc.

![Dropdeck on Windows](windows/docs/dashboard.png)

This repo holds two takes on the same idea:

| | What | Status |
|---|---|---|
| [**Windows**](windows/) | **Dropdeck** desktop app: Dashboard, Media (YouTube, YouTube Music, Spotify... with controls, volume and synced lyrics), Calendar (your own events, Windows reminders and Brightspace school deadlines), System stats, Notes (text and pictures), GitHub; weather beside the clock; pages you can switch off, reorder and resize; colour themes with a colour wheel; installer | v0.6.0, [download](https://github.com/Tejlilboy/dropdeck/releases/latest) |
| [**Linux (KDE Plasma 6)**](#linux-kde-plasma-6) | The original: a clock sheet plus other desktop customizations for KDE Plasma 6 on Garuda Linux (Mokka theme) | personal setup, installed by hand |

## Windows

Download `Dropdeck-Setup-<version>.exe` from the
[latest release](https://github.com/Tejlilboy/dropdeck/releases/latest), run it, and press
**Win+Alt+C**. No admin rights or Python needed. The installer isn't code-signed yet, so Windows
may ask you to confirm (**More info** → **Run anyway**).

- **Six pages:** Dashboard, Media, Calendar, System, Notes, GitHub (keys 1–6). Switch off any
  you don't use, and drag the tabs into any order.
- **School deadlines:** paste your Brightspace calendar link and assignments show up in the
  calendar, each due day marked with a dot in a colour you pick.
- **Notes:** a quick scratch pad; paste text or pictures in and grab them later.
- **Weather** beside the clock (optional, from Open-Meteo); click it for the next hours.
- **Media controls** for YouTube, YouTube Music, Spotify and anything else in Windows' media
  controls: cover art, seek, skip, app and system volume, and optional time-synced lyrics.
- **A clock pill that stays:** turn Auto hide off and the small clock at the top of the screen
  stays put, stepping aside only for fullscreen apps.
- **Resize each page** by dragging its edges in customize mode; the deck glides between sizes.
- **Your colours:** presets or a colour wheel for every colour, and a Custom preset that keeps
  your own.

How to set up school deadlines, weather, lyrics, notes and page order:
[windows/README.md → Setting up the extras](windows/README.md#setting-up-the-extras).
Full feature list, privacy details and build instructions: [windows/README.md](windows/README.md).

| | |
|---|---|
| ![Media page with synced lyrics](windows/docs/media.png) | ![Calendar with school deadlines](windows/docs/calendar.png) |
| ![Notes page with a picture](windows/docs/notes.png) | ![Weather beside the clock, next hours](windows/docs/weather.png) |
| ![System page](windows/docs/system.png) | ![Settings with the colour wheel](windows/docs/settings.png) |

*Screenshots use sample data.*

## Linux (KDE Plasma 6)

The original desktop setup (KDE Plasma 6, Garuda Mokka). These pieces are installed by hand.

| Folder / file | What it is | Installed / used from |
|---|---|---|
| `greeting/` | Top-left label: focused app name, or a time-of-day greeting on the empty desktop | `~/.local/share/plasma/plasmoids/local.greeting/` |
| `icons/garuda-grey.svg` | Garuda logo recoloured to Mocha greys; the launcher icon points at this file | used in place |
| `theme/greyify.py` | Builds grey copies of every Mokka theme (Plasma, Kvantum, colours, window borders, GTK) in `~` and selects them | `~/.local/share/...`, `~/.config/Kvantum`, `~/.themes` |
| `clock-hub/` | Panel clock pill (Plasma widget) + fallback popup; also holds the shared Calendar/System tabs | `~/.local/share/plasma/plasmoids/local.clockhub/` |
| `searchbar/` | Background app: bottom search bar (Meta+Alt) and top clock sheet (Meta+C / click clock) | run in place; started by `~/.config/autostart/local.searchbar.desktop` |
| `widget-check.sh` | Login health check; notifies if an update broke anything | `~/.config/autostart/local.widget-check.desktop` |

Outside this repo: the no-border panel preset at
`~/.config/panel-colorizer/presets/Mokka Carbon No Border/`.

After editing:

- Clock Hub: `kpackagetool6 -t Plasma/Applet -u clock-hub`, then `plasmashell --replace &`
- Search bar / clock sheet: `pkill -f searchbar/searchbar.py; python3 searchbar/searchbar.py &`
- Check everything: `./widget-check.sh --now`

## Repository notes

- [`LOG.md`](LOG.md) is the change log (Windows entries are marked **[Windows]**);
  [`PORTING-WINDOWS.md`](PORTING-WINDOWS.md) explains how the Linux clock sheet maps to Windows.
- [`CLAUDE.md`](CLAUDE.md) holds working notes for the AI coding assistant used on this project.

## License

[MIT](LICENSE). Third-party components and their licenses:
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
