#!/bin/bash
# Screenshot the Clock Hub widget's built-in popup without touching the panel.
# usage: tools/preview-clockhub.sh <tabIndex 0|1> <out.png>
# Installs from source, patches the INSTALLED copy to show the popup on that tab,
# screenshots it with plasmawindowed, then reinstalls the clean source again.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
P="$HOME/.local/share/plasma/plasmoids/local.clockhub/contents/ui"
OUT="${2:?usage: $0 <tab> <out.png>}"

kpackagetool6 -t Plasma/Applet -u "$REPO/clock-hub" >/dev/null
sed -i 's/preferredRepresentation: compactRepresentation/preferredRepresentation: fullRepresentation/' "$P/main.qml"
sed -i "s/currentIndex = (saved >= 0 \&\& saved < count) ? saved : 0;/currentIndex = $1;/; s/active: full.hub.expanded \&\& tabs.currentIndex === 1/active: true/" "$P/FullView.qml"

(plasmawindowed local.clockhub >/tmp/preview-clockhub.log 2>&1 &)
sleep 6
spectacle -b -n -a -o "$OUT" 2>/dev/null
sleep 1
pkill -x plasmawindowed
sleep 1

kpackagetool6 -t Plasma/Applet -u "$REPO/clock-hub" >/dev/null
grep -iE 'qml|error' /tmp/preview-clockhub.log | head
echo "saved $OUT"
