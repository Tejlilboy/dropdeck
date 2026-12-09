# Desktop customizations (KDE Plasma 6, Garuda Mokka)

| Folder / file | What it is | Installed / used from |
|---|---|---|
| `greeting/` | Top-left label: focused app name, or "Good evening, Tej" on the empty desktop | `~/.local/share/plasma/plasmoids/local.greeting/` |
| `icons/garuda-grey.svg` | Garuda logo recoloured to Mocha greys; the launcher icon points at this file | used in place |
| `theme/greyify.py` | Builds grey copies of every Mokka theme (Plasma, Kvantum, colours, window borders, GTK) in `~` and selects them | `~/.local/share/...`, `~/.config/Kvantum`, `~/.themes` |
| `clock-hub/` | Panel clock pill (Plasma widget) + fallback popup; also holds the shared Calendar/System tabs | `~/.local/share/plasma/plasmoids/local.clockhub/` |
| `searchbar/` | Background app: bottom search bar (Meta+Alt) and top clock sheet (Meta+C / click clock) | run in place; started by `~/.config/autostart/local.searchbar.desktop` |
| `widget-check.sh` | Login health check; notifies if an update broke anything | `~/.config/autostart/local.widget-check.desktop` |

Outside this repo: the no-border panel preset at
`~/.config/panel-colorizer/presets/Mokka Carbon No Border/`.

## After editing

- Clock Hub: `kpackagetool6 -t Plasma/Applet -u clock-hub`, then `plasmashell --replace &`
- Search bar / clock sheet: `pkill -f searchbar/searchbar.py; python3 searchbar/searchbar.py &`
- Check everything: `./widget-check.sh --now`
