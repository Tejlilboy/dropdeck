# Dropdeck

A deck of pages that drops down from the top edge of your screen. Press a hotkey, see your
calendar, your PC's vitals and your GitHub work, press Esc. More pages are coming.

![Dropdeck on Windows](windows/docs/calendar.png)

This repo holds two takes on the same idea:

| | What | Status |
|---|---|---|
| [**Windows**](windows/) | **Dropdeck** desktop app: Calendar (with your own events and Windows reminders), System stats, GitHub; settings, colour themes, installer | v0.2.0, [download](https://github.com/Tejlilboy/dropdeck/releases/latest) |
| [**Linux (KDE Plasma 6)**](#linux-kde-plasma-6) | The original: a clock sheet plus other desktop customizations for KDE Plasma 6 on Garuda Linux (Mokka theme) | personal setup, installed by hand |

## Windows

Download `Dropdeck-Setup-<version>.exe` from the
[latest release](https://github.com/Tejlilboy/dropdeck/releases/latest), run it, and press
**Win+Alt+C**. No admin rights or Python needed. The installer isn't code-signed yet, so Windows
may ask you to confirm (**More info** → **Run anyway**).

Features, privacy details and build instructions: [windows/README.md](windows/README.md).

| | |
|---|---|
| ![System page](windows/docs/system.png) | ![Settings](windows/docs/settings.png) |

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
