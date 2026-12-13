import QtQuick
import QtQuick.Layouts
import "units.js" as Units

// Settings overlay over the tab area (gear in the header). Everything applies immediately;
// Esc or the gear closes it.
Rectangle {
    id: panel

    required property QtObject bridge
    required property QtObject deck // the Sheet: customize mode and page sizes

    visible: false
    radius: Units.gridUnit * 0.75
    color: theme.base
    border.color: theme.surface0

    readonly property var modifiers: ["Win", "Ctrl", "Alt", "Shift"]
    property var heldMods: []
    property bool hotkeyTried: false

    function open() {
        loadHotkey();
        hotkeyTried = false;
        flick.contentY = 0;
        visible = true;
        forceActiveFocus();
    }
    function close() { picker.close(); visible = false; }

    function loadHotkey() {
        const parts = appSettings.hotkey.split("+");
        keyField.text = parts.pop();
        heldMods = parts;
    }
    function toggleMod(m) {
        const s = heldMods.slice();
        const i = s.indexOf(m);
        if (i >= 0) s.splice(i, 1); else s.push(m);
        heldMods = modifiers.filter(x => s.includes(x)); // keep Win+Ctrl+Alt+Shift order
    }
    readonly property string pendingHotkey: heldMods.concat([keyField.text.trim().toUpperCase()]).join("+")
    function applyHotkey() {
        hotkeyTried = true;
        if (bridge.setHotkey(pendingHotkey)) loadHotkey();
    }

    readonly property int countryIndex: {
        const list = appSettings.countries;
        for (let i = 0; i < list.length; i++) if (list[i].code === appSettings.country) return i;
        return 0;
    }
    function stepCountry(step) {
        const list = appSettings.countries;
        appSettings.country = list[(countryIndex + step + list.length) % list.length].code;
    }

    readonly property var roleNames: ({
        background: "Background", card: "Cards", highlight: "Highlight", text: "Text", accent: "Accent",
        school: "School"
    })
    function saveCity() {
        if (cityField.text.trim() === "") return;
        bridge.weather.setCity(cityField.text);
        cityField.text = "";
    }
    function saveFeed() {
        if (feedField.text.trim() === "") return;
        if (bridge.school.setFeed(feedField.text)) feedField.text = "";
    }
    function agoText(ms) {
        const m = Math.max(0, Math.floor((Date.now() - ms) / 60000));
        if (m < 1) return "just now";
        if (m < 60) return m + " min ago";
        if (m < 1440) return Math.floor(m / 60) + " h ago";
        return Math.floor(m / 1440) + " d ago";
    }

    MouseArea {
        anchors.fill: parent
        onWheel: wheel => wheel.accepted = true
        onClicked: panel.forceActiveFocus()
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) { if (picker.visible) picker.close(); else close(); }
        else if (![Qt.Key_Left, Qt.Key_Right, Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Up, Qt.Key_Down].includes(event.key)) return;
        event.accepted = true;
    }

    component Heading: Text {
        font.bold: true
        font.pixelSize: 12
        color: theme.subtext0
        Layout.topMargin: 4
    }
    component Label: Text {
        color: theme.text
        Layout.preferredWidth: 78
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: 12
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        RowLayout {
            id: body
            width: flick.width
            spacing: 18

            // ---- General ----
            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 1
                Layout.fillWidth: true
                spacing: 8

                Heading { text: "HOTKEY" }
                RowLayout {
                    spacing: 4
                    Repeater {
                        model: panel.modifiers
                        delegate: Chip {
                            required property string modelData
                            text: modelData
                            selected: panel.heldMods.includes(modelData)
                            onClicked: panel.toggleMod(modelData)
                        }
                    }
                    Text { text: "+"; color: theme.subtext0 }
                    Field {
                        id: keyField
                        Layout.preferredWidth: 44
                        bold: true
                        input.maximumLength: 3
                        input.horizontalAlignment: TextInput.AlignHCenter
                        onAccepted: panel.applyHotkey()
                    }
                }
                RowLayout {
                    spacing: 6
                    Chip {
                        text: "Apply"
                        selected: panel.pendingHotkey !== appSettings.hotkey
                        onClicked: panel.applyHotkey()
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        font.pixelSize: 12
                        text: panel.bridge.hotkeyError !== "" ? panel.bridge.hotkeyError
                              : panel.hotkeyTried ? "Saved: " + appSettings.hotkey
                              : "Current: " + appSettings.hotkey
                        color: panel.bridge.hotkeyError !== "" ? theme.accent : theme.subtext0
                    }
                }

                Heading { text: "CLOCK" }
                RowLayout {
                    spacing: 4
                    Chip { text: "12-hour"; selected: !appSettings.use24h; onClicked: appSettings.use24h = false }
                    Chip { text: "24-hour"; selected: appSettings.use24h; onClicked: appSettings.use24h = true }
                }

                Heading { text: "HOLIDAYS" }
                RowLayout {
                    spacing: 4
                    NavButton { iconName: "chevron-left"; onClicked: panel.stepCountry(-1) }
                    Text {
                        Layout.preferredWidth: 130
                        horizontalAlignment: Text.AlignHCenter
                        text: appSettings.countries[panel.countryIndex].name
                        color: theme.text
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    NavButton { iconName: "chevron-right"; onClicked: panel.stepCountry(1) }
                }

                Heading { text: "PAGES" }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: [["dashboard", "Dashboard"], ["media", "Media"], ["calendar", "Calendar"],
                                ["system", "System"], ["notes", "Notes"], ["github", "GitHub"]]
                        delegate: Chip {
                            required property var modelData
                            readonly property int place: appSettings.shownPages.indexOf(modelData[0])
                            readonly property bool shown: place >= 0
                            text: (shown ? (place + 1) + "  " : "") + modelData[1]
                            selected: shown
                            onClicked: appSettings.setPageShown(modelData[0], !shown)
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    color: theme.overlay0
                    text: "Click a page to switch it on or off; one you switch on goes last. To reorder, turn on Customize below, close settings and drag the tabs. At least one page stays on."
                }
                Text {
                    Layout.topMargin: 2
                    text: "GitHub"
                    color: theme.subtext0
                    font.pixelSize: 12
                    font.bold: true
                }
                RowLayout {
                    spacing: 6
                    Text {
                        text: panel.bridge.github.allowed ? "Access allowed" : "No access (asks first)"
                        color: theme.subtext0
                        font.pixelSize: 12
                    }
                    Chip {
                        visible: panel.bridge.github.allowed
                        text: "Revoke"
                        onClicked: panel.bridge.github.setAllowed(false)
                    }
                }

                Heading { text: "SCHOOL CALENDAR" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Field {
                        id: feedField
                        Layout.fillWidth: true
                        placeholder: panel.bridge.school.configured ? "Linked \u00b7 paste a new link to replace" : "Paste your Brightspace calendar link"
                        input.echoMode: TextInput.Password
                        onAccepted: panel.saveFeed()
                    }
                    Chip {
                        text: "Save"
                        selected: feedField.text.trim() !== ""
                        onClicked: panel.saveFeed()
                    }
                }
                RowLayout {
                    spacing: 6
                    visible: panel.bridge.school.configured || panel.bridge.school.error !== ""
                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 210
                        wrapMode: Text.Wrap
                        font.pixelSize: 12
                        color: panel.bridge.school.error !== "" ? theme.text : theme.subtext0
                        text: panel.bridge.school.busy ? "Syncing\u2026"
                              : panel.bridge.school.error !== "" ? panel.bridge.school.error
                              : panel.bridge.school.count + (panel.bridge.school.count === 1 ? " deadline ahead" : " deadlines ahead")
                                + (panel.bridge.school.syncedAt > 0 ? " \u00b7 synced " + panel.agoText(panel.bridge.school.syncedAt) : "")
                    }
                    Chip {
                        visible: panel.bridge.school.configured
                        text: "Refresh"
                        onClicked: panel.bridge.school.refresh()
                    }
                    Chip {
                        visible: panel.bridge.school.configured
                        text: "Remove"
                        onClicked: panel.bridge.school.removeFeed()
                    }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    color: theme.overlay0
                    text: "Brightspace \u2192 Calendar \u2192 Subscribe, then copy the link. It's stored encrypted on this PC and checked hourly. Deadlines show as dots in the calendar."
                }

                Heading { text: "WEATHER" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Field {
                        id: cityField
                        Layout.fillWidth: true
                        placeholder: panel.bridge.weather.configured ? panel.bridge.weather.place : "Your city (e.g. Toronto)"
                        onAccepted: panel.saveCity()
                    }
                    Chip {
                        text: "Save"
                        selected: cityField.text.trim() !== ""
                        onClicked: panel.saveCity()
                    }
                }
                RowLayout {
                    spacing: 4
                    Chip { text: "\u00b0C"; selected: panel.bridge.weather.unit === "C"; onClicked: panel.bridge.weather.setUnit("C") }
                    Chip { text: "\u00b0F"; selected: panel.bridge.weather.unit === "F"; onClicked: panel.bridge.weather.setUnit("F") }
                    Chip {
                        visible: panel.bridge.weather.configured
                        text: "Remove"
                        onClicked: panel.bridge.weather.remove()
                    }
                    Text {
                        Layout.leftMargin: 4
                        visible: panel.bridge.weather.busy || panel.bridge.weather.error !== ""
                        text: panel.bridge.weather.busy ? "Looking up\u2026" : panel.bridge.weather.error
                        color: panel.bridge.weather.error !== "" ? theme.text : theme.subtext0
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: 200
                    }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    color: theme.overlay0
                    text: "Shows beside the clock; click it for the next hours. From open-meteo.com: sends only your city's rough location, at launch and when the deck opens (at most every 30 minutes)."
                }

                Heading { text: "LYRICS" }
                RowLayout {
                    spacing: 4
                    Chip { text: "On"; selected: panel.bridge.lyrics.allowed; onClicked: { appSettings.lyricsAsked = true; panel.bridge.lyrics.setAllowed(true); } }
                    Chip { text: "Off"; selected: !panel.bridge.lyrics.allowed; onClicked: panel.bridge.lyrics.setAllowed(false) }
                    Chip {
                        visible: panel.bridge.lyrics.cacheCount > 0
                        text: "Clear (" + panel.bridge.lyrics.cacheCount + (panel.bridge.lyrics.cacheCount === 1 ? " song)" : " songs)")
                        onClicked: panel.bridge.lyrics.clear()
                    }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    color: theme.overlay0
                    text: "From lrclib.net: sends the playing song's title, artist, album and length. Keeps up to 1,000 songs; unplayed ones go after 30 days."
                }

                Heading { text: "AUTO HIDE" }
                RowLayout {
                    spacing: 4
                    Chip { text: "On"; selected: appSettings.autoHide; onClicked: appSettings.autoHide = true }
                    Chip { text: "Off"; selected: !appSettings.autoHide; onClicked: appSettings.autoHide = false }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    color: theme.overlay0
                    text: appSettings.autoHide
                          ? "The clock pill slides away when the mouse is elsewhere or a window covers it."
                          : "The clock pill stays on screen. It hides only while a fullscreen app is in front."
                }

                Heading { text: "CUSTOMIZE" }
                RowLayout {
                    spacing: 4
                    Chip { text: "On"; selected: panel.deck.customize; onClicked: panel.deck.customize = true }
                    Chip { text: "Off"; selected: !panel.deck.customize; onClicked: panel.deck.customize = false }
                    Chip {
                        visible: panel.deck.hasCustomSizes
                        text: "Reset sizes"
                        onClicked: panel.deck.resetSizes()
                    }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    color: theme.overlay0
                    text: "When on, close settings: drag the deck's left, right or bottom edge to resize it (each page keeps its own size), or drag a tab to reorder the pages."
                }

                Heading { text: "START WITH WINDOWS" }
                RowLayout {
                    spacing: 4
                    Chip { text: "On"; selected: appSettings.startWithWindows; onClicked: appSettings.startWithWindows = true }
                    Chip { text: "Off"; selected: !appSettings.startWithWindows; onClicked: appSettings.startWithWindows = false }
                }

                RowLayout {
                    Layout.topMargin: 6
                    spacing: 8
                    Chip {
                        text: "Quit Dropdeck"
                        onClicked: panel.bridge.quit()
                    }
                    Text { text: "v" + appSettings.version; color: theme.overlay0; font.pixelSize: 11 }
                }
            }

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: theme.surface0
            }

            // ---- Colours ----
            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 1
                Layout.fillWidth: true
                spacing: 8

                Heading { text: "COLOURS" }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: theme.presets
                        delegate: Chip {
                            required property string modelData
                            text: modelData
                            selected: theme.preset === modelData
                            // Custom: your own colours from last time; until you change one, it's dim
                            opacity: modelData === "Custom" && !theme.hasCustom ? 0.45 : 1
                            onClicked: theme.applyPreset(modelData)
                        }
                    }
                }

                Repeater {
                    model: theme.roles
                    delegate: RowLayout {
                        id: roleRow
                        required property var modelData
                        spacing: 8
                        Label { text: panel.roleNames[roleRow.modelData.role] }
                        MouseArea { // opens the colour wheel
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: picker.openFor(roleRow.modelData.role, panel.roleNames[roleRow.modelData.role], roleRow.modelData.value)
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.containsMouse ? 26 : 22
                                height: width
                                radius: width / 2
                                color: roleRow.modelData.value
                                border.color: parent.containsMouse ? theme.text : theme.overlay0
                                Behavior on width { NumberAnimation { duration: 100 } }
                            }
                        }
                        Field {
                            id: hex
                            Layout.fillWidth: true
                            Layout.maximumWidth: 110
                            text: roleRow.modelData.value
                            invalid: text.trim() !== "" && !/^#?[0-9a-fA-F]{6}$/.test(text.trim())
                            function commit() {
                                let v = text.trim();
                                if (/^[0-9a-fA-F]{6}$/.test(v)) v = "#" + v;
                                if (!theme.setColor(roleRow.modelData.role, v)) text = roleRow.modelData.value;
                            }
                            onAccepted: commit()
                            onEditingFinished: commit()
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    color: theme.overlay0
                    text: "Click a circle for the colour wheel, or type a hex code. Your own colours are kept under Custom. Highlight: selected tab, today, borders."
                }
            }
        }
    }

    ColorPicker {
        id: picker
        objectName: "colorPicker"
        x: Math.round(panel.width / 2) + 2
        y: 8
        width: panel.width - x - 8
        height: Math.min(250, panel.height - 16)
        onFinished: panel.forceActiveFocus()
    }
}
