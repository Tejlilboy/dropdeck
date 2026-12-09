import QtQuick
import QtQuick.Layouts
import "units.js" as Units

// Settings overlay over the tab area (gear in the header). Everything applies immediately;
// Esc or the gear closes it.
Rectangle {
    id: panel

    required property QtObject bridge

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
    function close() { visible = false; }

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
        background: "Background", card: "Cards", highlight: "Highlight", text: "Text", accent: "Accent"
    })

    MouseArea {
        anchors.fill: parent
        onWheel: wheel => wheel.accepted = true
        onClicked: panel.forceActiveFocus()
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) close();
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

                Heading { text: "GITHUB TAB" }
                RowLayout {
                    spacing: 4
                    Chip { text: "Show"; selected: appSettings.showGitHub; onClicked: appSettings.showGitHub = true }
                    Chip { text: "Hide"; selected: !appSettings.showGitHub; onClicked: appSettings.showGitHub = false }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    color: theme.overlay0
                    text: "Your repos and commits. The tab walks you through connecting."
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
                        text: "Quit clock sheet"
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
                            onClicked: theme.applyPreset(modelData)
                        }
                    }
                    Chip { text: "Custom"; visible: theme.preset === "Custom"; selected: true }
                }

                Repeater {
                    model: theme.roles
                    delegate: RowLayout {
                        id: roleRow
                        required property var modelData
                        spacing: 8
                        Label { text: panel.roleNames[roleRow.modelData.role] }
                        Rectangle {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            radius: 11
                            color: roleRow.modelData.value
                            border.color: theme.overlay0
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
                    text: "Hex, e.g. #1c1c1c. Highlight: selected tab, today, borders."
                }
            }
        }
    }
}
