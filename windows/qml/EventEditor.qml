import QtQuick
import QtQuick.Layouts
import "mocha.js" as Mocha
import "units.js" as Units

// Add/edit one of your own events: title, all-day or start/end time, reminder, description.
// Enter in the title (or Ctrl+Enter anywhere) saves; Esc cancels.
Rectangle {
    id: ed

    required property QtObject calendar // bridge.calendar
    property var event: null             // the event being edited, null for a new one
    property date date: new Date()
    property bool allDay: false
    property int reminder: 15            // minutes before; -1 = none

    readonly property string startValue: parseTime(startField.text)
    readonly property string endValue: endField.text.trim() === "" ? "" : parseTime(endField.text)
    readonly property bool startOk: allDay || startValue !== ""
    readonly property bool endOk: allDay || endField.text.trim() === ""
                                  || (endValue !== "" && startValue !== "" && endValue > startValue)
    readonly property bool canSave: titleField.text.trim() !== "" && startOk && endOk

    readonly property var reminders: [
        { label: "None", minutes: -1 }, { label: "At start", minutes: 0 }, { label: "5 min", minutes: 5 },
        { label: "15 min", minutes: 15 }, { label: "30 min", minutes: 30 }, { label: "1 hour", minutes: 60 },
        { label: "1 day", minutes: 1440 }
    ]

    visible: false
    radius: Units.gridUnit * 0.75
    color: Mocha.base
    border.color: Mocha.surface0

    function pad2(n) { return n < 10 ? "0" + n : "" + n; }
    // "9", "9:30", "930pm", "9:30 PM", "21:30" -> "HH:mm" ("" if not a time)
    function parseTime(s) {
        const m = /^\s*(\d{1,2})(?::?(\d{2}))?\s*(?:([ap])\.?m?\.?)?\s*$/i.exec(s);
        if (!m) return "";
        let h = Number(m[1]);
        const min = m[2] ? Number(m[2]) : 0;
        if (min > 59) return "";
        if (m[3]) {
            if (h < 1 || h > 12) return "";
            h = h % 12 + (m[3].toLowerCase() === "p" ? 12 : 0);
        } else if (h > 23) {
            return "";
        }
        return pad2(h) + ":" + pad2(min);
    }
    function showTime(hhmm) {
        if (!hhmm) return "";
        const p = hhmm.split(":");
        return Qt.formatTime(new Date(2000, 0, 1, Number(p[0]), Number(p[1])), Qt.locale().timeFormat(Locale.ShortFormat));
    }
    function iso(d) { return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()); }

    function open(day, ev) {
        date = day;
        event = ev || null;
        titleField.text = ev ? ev.title : "";
        descField.text = ev ? ev.description : "";
        allDay = ev ? ev.allDay : false;
        reminder = ev ? ev.reminder : 15;
        let start = ev ? ev.start : "09:00";
        if (!ev && iso(day) === iso(new Date())) {
            const next = Math.min(23, new Date().getHours() + 1); // next full hour today
            start = pad2(next) + ":00";
        }
        startField.text = showTime(start);
        const h = Number(start.split(":")[0]);
        endField.text = ev ? showTime(ev.end) : (h < 23 ? showTime(pad2(h + 1) + start.slice(2)) : "");
        visible = true;
        titleField.input.forceActiveFocus();
    }
    function close() { visible = false; }
    function save() {
        if (!canSave) return;
        calendar.saveEvent({
            id: event ? event.id : "",
            date: iso(date),
            allDay: allDay,
            start: allDay ? "09:00" : startValue,
            end: allDay ? "" : endValue,
            title: titleField.text,
            description: descField.text,
            reminder: reminder
        });
        close();
    }

    // Swallow clicks/scrolls so nothing underneath reacts; keep keys from reaching the sheet.
    MouseArea {
        anchors.fill: parent
        onWheel: wheel => wheel.accepted = true
        onClicked: ed.forceActiveFocus()
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) close();
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) save();
        else if (![Qt.Key_Left, Qt.Key_Right, Qt.Key_Tab, Qt.Key_Backtab].includes(event.key)) return;
        event.accepted = true;
    }

    component Field: Rectangle {
        id: field
        property alias text: input.text
        property alias input: input
        property alias bold: input.font.bold
        property string placeholder
        property bool invalid: false
        signal accepted()
        signal editingFinished()
        implicitHeight: 30
        radius: 8
        color: Mocha.crust
        border.color: invalid ? Mocha.peach : input.activeFocus ? Mocha.overlay0 : Mocha.surface0
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            color: Mocha.text
            selectionColor: Mocha.surface2
            selectedTextColor: Mocha.text
            activeFocusOnTab: true
            clip: true
            onAccepted: field.accepted()
            onEditingFinished: field.editingFinished()
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text.length === 0
                text: field.placeholder
                color: Mocha.overlay0
            }
        }
    }

    component Chip: MouseArea {
        id: chip
        property string text
        property bool selected: false
        implicitHeight: 26
        implicitWidth: label.implicitWidth + 20
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: chip.selected ? Mocha.surface1 : chip.containsMouse ? Mocha.surface0 : Mocha.crust
            border.color: Mocha.surface0
        }
        Text {
            id: label
            anchors.centerIn: parent
            text: chip.text
            font.pixelSize: 12
            font.bold: true
            color: chip.selected || chip.containsMouse ? Mocha.text : Mocha.subtext0
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: (ed.event ? "Edit event · " : "New event · ") + Qt.formatDate(ed.date, "dddd, MMMM d")
                color: Mocha.text
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Chip {
                text: "All day"
                selected: ed.allDay
                onClicked: ed.allDay = !ed.allDay
            }
        }

        Field {
            id: titleField
            Layout.fillWidth: true
            placeholder: "Title"
            bold: true
            onAccepted: ed.save()
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            enabled: !ed.allDay
            opacity: ed.allDay ? 0.4 : 1
            Text { text: "Start"; color: Mocha.subtext0 }
            Field {
                id: startField
                Layout.preferredWidth: 110
                placeholder: "9:00 AM"
                invalid: !ed.startOk
                onEditingFinished: if (ed.startValue) text = ed.showTime(ed.startValue)
                onAccepted: ed.save()
            }
            Text { text: "End"; color: Mocha.subtext0 }
            Field {
                id: endField
                Layout.preferredWidth: 110
                placeholder: "optional"
                invalid: !ed.endOk
                onEditingFinished: if (ed.endValue) text = ed.showTime(ed.endValue)
                onAccepted: ed.save()
            }
            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text { text: "Remind"; color: Mocha.subtext0; Layout.rightMargin: 2 }
            Repeater {
                model: ed.reminders
                delegate: Chip {
                    required property var modelData
                    text: modelData.label
                    selected: ed.reminder === modelData.minutes
                    onClicked: ed.reminder = modelData.minutes
                }
            }
            Item { Layout.fillWidth: true }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: Mocha.crust
            border.color: descField.activeFocus ? Mocha.overlay0 : Mocha.surface0
            Flickable {
                id: descFlick
                anchors.fill: parent
                anchors.margins: 8
                contentHeight: descField.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: descField
                    width: descFlick.width
                    wrapMode: TextEdit.Wrap
                    color: Mocha.text
                    selectionColor: Mocha.surface2
                    selectedTextColor: Mocha.text
                    activeFocusOnTab: true
                    onCursorRectangleChanged: {
                        if (cursorRectangle.y + cursorRectangle.height > descFlick.contentY + descFlick.height)
                            descFlick.contentY = cursorRectangle.y + cursorRectangle.height - descFlick.height;
                        else if (cursorRectangle.y < descFlick.contentY)
                            descFlick.contentY = cursorRectangle.y;
                    }
                    Text {
                        visible: descField.text.length === 0
                        text: "Description"
                        color: Mocha.overlay0
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Chip {
                visible: ed.event !== null
                text: "Delete"
                onClicked: {
                    ed.calendar.deleteEvent(ed.event.id);
                    ed.close();
                }
            }
            Item { Layout.fillWidth: true }
            Chip { text: "Cancel"; onClicked: ed.close() }
            Chip {
                text: "Save"
                selected: true
                enabled: ed.canSave
                opacity: ed.canSave ? 1 : 0.4
                onClicked: ed.save()
            }
        }
    }
}
