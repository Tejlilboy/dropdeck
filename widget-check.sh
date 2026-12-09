#!/bin/bash
# Login health check for the custom desktop pieces: Clock Hub, Search Bar + Clock Sheet,
# their global shortcuts, the Greeting widget, the Panel Colorizer presets and the grey look.
# A Plasma/Qt update can change APIs they depend on; if either fails to load,
# this pops up a notification with the error instead of failing silently.
#
# Runs automatically at login (via ~/.config/autostart/local.widget-check.desktop).
# Run by hand any time with:  ~/Documents/projects/widget-check.sh --now

LOG="$HOME/.cache/widget-check.log"
SEARCHBAR="$HOME/Documents/projects/searchbar/searchbar.py"
problems=()

[[ "$1" == "--now" ]] || sleep 45   # let Plasma and autostart apps finish starting

# ── Search Bar: must be running and answering on D-Bus ──────────────────────
if ! qdbus6 local.searchbar / >/dev/null 2>&1; then
    # Try starting it once and capture why it fails.
    setsid python3 "$SEARCHBAR" >"$HOME/.cache/searchbar.log" 2>&1 </dev/null &
    sleep 5
    if ! qdbus6 local.searchbar / >/dev/null 2>&1; then
        problems+=("Search Bar won't start: $(tail -n 2 "$HOME/.cache/searchbar.log" | tr '\n' ' ')")
    fi
fi

# ── Search Bar / Clock Sheet: QML problems reported by the app itself ───────
STATUS="$HOME/.cache/searchbar-status.txt"
if qdbus6 local.searchbar / >/dev/null 2>&1; then
    for _ in 1 2 3 4; do [[ -s "$STATUS" ]] && break; sleep 2; done   # app writes it ~5s after start
    if [[ -s "$STATUS" && "$(head -c 2 "$STATUS")" != "OK" ]]; then
        problems+=("Search Bar / Clock Sheet: $(head -n 2 "$STATUS" | tr '\n' ' ' | cut -c1-300)")
    fi
fi

# ── Global shortcuts still registered (Meta+Alt search, Meta+C clock) ────────
for action in toggle toggleClock; do
    keys=$(gdbus call --session -d org.kde.kglobalaccel -o /kglobalaccel \
           -m org.kde.KGlobalAccel.shortcutKeys "['searchbar','$action','','']" 2>/dev/null)
    [[ "$keys" == *"[(["* ]] || problems+=("Shortcut '$action' is no longer registered with KDE.")
done

# ── Panel Colorizer: still using the no-border preset when apps are open ────
PRESET="$HOME/.config/panel-colorizer/presets/Mokka Carbon No Border/settings.json"
[[ -s "$PRESET" ]] || problems+=("No-border panel preset file is missing (outlines will come back).")
grep -q 'Mokka Carbon No Border' "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" \
    || problems+=("Panel Colorizer no longer uses the no-border preset (outlines will come back).")
RAISED="$HOME/.config/panel-colorizer/presets/Mokka Top Panel Raised/settings.json"
[[ -s "$RAISED" ]] && grep -q 'Mokka Top Panel Raised' "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" \
    || problems+=("Top bar no longer uses the 'Mokka Top Panel Raised' preset (items will drop 2px).")

# ── Look: grey accent, grey avatar, right panel docked flush ────────────────
grep -A20 '^\[Colors:Selection\]' "$HOME/.config/kdeglobals" | grep -q '^DecorationFocus=166,173,200$' \
    || problems+=("Accent is no longer grey (colour scheme was re-applied). Re-run: plasma-apply-colorscheme --accent-color '#a6adc8'")
[[ -s "$HOME/.face.icon" ]] \
    || problems+=("Grey avatar ~/.face.icon is gone. Restore: cp ~/Documents/projects/icons/avatar.png ~/.face.icon")
grep -A2 '^\[PlasmaViews\]\[Panel 33\]$' "$HOME/.config/plasmashellrc" | grep -q '^floating=0$' \
    || problems+=("Right panel is floating again (gap on the desktop).")
grep -q '"top": 2' "$RAISED" 2>/dev/null \
    || problems+=("'Mokka Top Panel Raised' preset lost its 2px raise.")

# ── Grey copies of the Mokka themes still selected (theme/greyify.py) ───────
FIX="python3 ~/Documents/projects/theme/greyify.py"
grey_ok=1
[[ "$(kreadconfig6 --file plasmarc --group Theme --key name)" == "Mokka-Grey" ]] || grey_ok=0
[[ "$(kreadconfig6 --group General --key ColorScheme)" == "MokkaGrey" ]] || grey_ok=0
[[ "$(kreadconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme)" == "__aurorae__svg__CatppuccinMocha-Grey" ]] || grey_ok=0
[[ "$(kreadconfig6 --group Icons --key Theme)" == "Tela-circle-grey-dark" ]] || grey_ok=0
grep -q '^theme=MokkaGrey$' "$HOME/.config/Kvantum/kvantum.kvconfig" 2>/dev/null || grey_ok=0
grep -q '^gtk-theme-name=Catppuccin-Grey-Dark$' "$HOME/.config/gtk-3.0/settings.ini" 2>/dev/null || grey_ok=0
for d in "$HOME/.local/share/plasma/desktoptheme/Mokka-Grey" "$HOME/.config/Kvantum/MokkaGrey" \
         "$HOME/.local/share/aurorae/themes/CatppuccinMocha-Grey" "$HOME/.themes/Catppuccin-Grey-Dark"; do
    [[ -d "$d" ]] || grey_ok=0
done
((grey_ok)) || problems+=("Some themes switched back to purple Mokka (global theme re-applied?). Fix: $FIX")

# ── Packages these depend on, kept from being removed as orphans ─────────────
for pkg in pyside6 plasma6-applets-panel-colorizer; do
    pacman -Qi "$pkg" 2>/dev/null | grep -q '^Install Reason *: Explicitly' \
        || problems+=("$pkg is only installed as a dependency; an orphan cleanup could remove it. Run: sudo pacman -D --asexplicit $pkg")
done

# ── Clock Hub: still in the panel, and no QML errors since plasmashell started ─
if ! grep -q '^plugin=local.clockhub$' "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc"; then
    problems+=("Clock Hub is no longer in the panel.")
fi
grep -q '^plugin=local.greeting$' "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" \
    || problems+=("Greeting widget is no longer in the top-left of the panel.")
grep -q 'garuda-grey.svg' "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" \
    || problems+=("App launcher no longer uses the grey Garuda logo.")
if pid=$(pgrep -xo plasmashell); then
    since=$(date -d "$(ps -o lstart= -p "$pid")" '+%F %T')
    err=$(journalctl --user --since "$since" -o cat --no-pager 2>/dev/null \
          | grep -m 2 -iE '(clockhub|greeting).*(error|unavailable|TypeError|ReferenceError|is not a type|not installed)')
    [[ -n "$err" ]] && problems+=("Panel widget error: ${err:0:300}")
fi

# ── Report ──────────────────────────────────────────────────────────────────
{
    echo "== $(date '+%F %T')"
    if ((${#problems[@]})); then printf '%s\n' "${problems[@]}"; else echo "OK"; fi
} >>"$LOG"

if ((${#problems[@]})); then
    notify-send -u critical -a "Widget check" -i dialog-warning \
        "A custom widget broke (likely after an update)" \
        "$(printf '• %s\n' "${problems[@]}")
Fix: ask Claude with this message, or roll back with a snapper snapshot.
Log: ~/.cache/widget-check.log"
    exit 1
fi
[[ "$1" == "--now" ]] && echo "All widgets OK"
exit 0
