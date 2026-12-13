import QtQuick
import QtQuick.Layouts
import "mocha.js" as Mocha
import "units.js" as Units

// Mocha month calendar: ISO week numbers, Julian dates under each day, US holidays, own events.
// Click a day to see its events on the right; scroll the grid to change month.
// Add an event: click the events card (or its +), or double-click a day. Click an event to edit it.
Item {
    id: calTab

    required property var hub          // { now, today, expanded }
    required property QtObject calendar // bridge.calendar: events(year) -> { "yyyy-MM-dd": [event] }
    property bool sideEvents: false
    readonly property bool editing: editor.visible

    property date selectedDate: hub.today
    property int year: hub.today.getFullYear()
    property int month: hub.today.getMonth() // 0-based
    property var holidayCache: ({})          // year -> map from calendar.events()

    readonly property int firstDay: Qt.locale().firstDayOfWeek % 7 // 0 = Sunday
    readonly property var cells: buildCells(year, month)
    readonly property var selectedEvents: eventsFor(selectedDate, holidayCache)

    function pad2(n) { return n < 10 ? "0" + n : "" + n; }
    function iso(d) { return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()); }
    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }
    function eventsFor(d, cache) {
        const y = cache[d.getFullYear()];
        return (y && y[iso(d)]) || [];
    }
    function eventColor(ev) {
        return ev.kind === "user" ? Mocha.blue : ev.kind === "school" ? theme.school : ev.federal ? theme.accent : Mocha.teal;
    }
    function eventTime(ev) {
        if (ev.kind === "school")
            return (ev.time ? "Due " + editor.showTime(ev.time) : "Due") + (ev.course ? "  ·  " + ev.course : "");
        if (ev.kind !== "user") return "Holiday";
        if (ev.allDay) return "All day";
        return editor.showTime(ev.start) + (ev.end ? " – " + editor.showTime(ev.end) : "");
    }
    function julianDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() - 13).getDate(); }
    function isoWeek(d) {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7));
        const yearStart = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
        return Math.ceil(((t - yearStart) / 86400000 + 1) / 7);
    }
    function buildCells(y, m) {
        const offset = (new Date(y, m, 1).getDay() - firstDay + 7) % 7;
        const out = [];
        for (let i = 0; i < 42; i++) out.push(new Date(y, m, 1 - offset + i));
        return out;
    }
    function goTo(y, m) {
        const d = new Date(y, m, 1);
        year = d.getFullYear();
        month = d.getMonth();
    }
    function resetToToday() {
        goTo(hub.today.getFullYear(), hub.today.getMonth());
        selectedDate = hub.today;
    }
    function loadYears() {
        const c = Object.assign({}, holidayCache);
        let changed = false;
        for (let y = year - 1; y <= year + 1; y++) {
            if (!(y in c)) { c[y] = calendar.events(y); changed = true; }
        }
        if (changed) holidayCache = c;
    }
    onYearChanged: loadYears()
    Component.onCompleted: loadYears()

    Connections {
        target: calTab.hub
        function onExpandedChanged() {
            if (calTab.hub.expanded) {
                editor.close();
                calTab.resetToToday();
            }
        }
    }
    Connections {
        target: calTab.calendar
        function onChanged() {
            calTab.holidayCache = ({});
            calTab.loadYears();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Units.largeSpacing

        // ── Header: month + navigation ──────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: Units.smallSpacing

            Text {
                text: Qt.locale().standaloneMonthName(calTab.month)
                color: theme.text
                font.bold: true
                font.pixelSize: Units.gridUnit * 1.05
            }
            Text {
                text: calTab.year
                color: theme.overlay0
                font.bold: true
                font.pixelSize: Units.gridUnit * 1.05
            }
            Item { Layout.fillWidth: true }

            NavButton { iconName: "chevron-left"; onClicked: calTab.goTo(calTab.year, calTab.month - 1) }
            NavButton { label: "Today"; onClicked: calTab.resetToToday() }
            NavButton { iconName: "chevron-right"; onClicked: calTab.goTo(calTab.year, calTab.month + 1) }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: calTab.sideEvents ? 2 : 1
            columnSpacing: Units.largeSpacing
            rowSpacing: Units.largeSpacing

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Units.largeSpacing

                // ── Weekday names ───────────────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: grid.spacing

                    Item { Layout.preferredWidth: weekCol.width }
                    Repeater {
                        model: 7
                        delegate: Text {
                            required property int index
                            readonly property int weekday: (calTab.firstDay + index) % 7 // 0=Sun..6=Sat
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            horizontalAlignment: Text.AlignHCenter
                            text: Qt.locale().dayName(weekday, Locale.ShortFormat)
                            color: weekday === 0 || weekday === 6 ? theme.text : theme.subtext0
                            font.bold: true
                            font.pixelSize: Units.smallFont
                        }
                    }
                }

                // ── Week numbers + day grid ─────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: grid.spacing

                    Column {
                        id: weekCol
                        Layout.fillHeight: true
                        width: Units.gridUnit * 1.4
                        spacing: grid.spacing
                        Repeater {
                            model: 6
                            delegate: Text {
                                required property int index
                                // The row's Thursday decides its ISO week, whatever the first weekday is.
                                readonly property date thursday: calTab.cells[index * 7 + (4 - calTab.firstDay + 7) % 7]
                                width: weekCol.width
                                height: grid.cellHeight
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: calTab.isoWeek(thursday)
                                color: theme.overlay0
                                font.italic: true
                                font.pixelSize: Units.smallFont
                            }
                        }
                    }

                    Item {
                        id: gridArea
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        WheelHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: event => {
                                if (event.angleDelta.y > 0) calTab.goTo(calTab.year, calTab.month - 1);
                                else if (event.angleDelta.y < 0) calTab.goTo(calTab.year, calTab.month + 1);
                            }
                        }

                        Grid {
                            id: grid
                            columns: 7
                            spacing: Units.smallSpacing
                            readonly property real cellWidth: (gridArea.width - spacing * 6) / 7
                            readonly property real cellHeight: (gridArea.height - spacing * 5) / 6

                            Repeater {
                                model: calTab.cells
                                delegate: MouseArea {
                                    id: cell
                                    required property var modelData
                                    readonly property date date: modelData
                                    readonly property bool inMonth: date.getMonth() === calTab.month
                                    readonly property bool isToday: calTab.sameDay(date, calTab.hub.today)
                                    readonly property bool isSelected: calTab.sameDay(date, calTab.selectedDate)
                                    readonly property var events: calTab.eventsFor(date, calTab.holidayCache).filter(e => !e.done)
                                    readonly property string sub: events.length ? events[0].title : String(calTab.julianDay(date))

                                    width: grid.cellWidth
                                    height: grid.cellHeight
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        calTab.selectedDate = date;
                                        if (!inMonth) calTab.goTo(date.getFullYear(), date.getMonth());
                                    }
                                    onDoubleClicked: editor.open(date, null)

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: Math.min(width, height) * 0.3
                                        color: cell.isToday ? theme.surface2
                                             : cell.isSelected ? theme.surface0
                                             : cell.containsMouse ? Qt.rgba(0.3, 0.3, 0.3, 0.55)
                                             : "transparent"
                                        border.width: cell.isSelected && !cell.isToday ? 1.5 : 0
                                        border.color: theme.overlay0
                                        Behavior on color { ColorAnimation { duration: Units.shortDuration } }
                                    }

                                    Column {
                                        anchors.centerIn: parent
                                        opacity: cell.inMonth ? 1 : 0.35
                                        spacing: 0

                                        Row {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            height: 5
                                            spacing: 3
                                            Repeater {
                                                model: Math.min(cell.events.length, 3)
                                                delegate: Rectangle {
                                                    required property int index
                                                    width: 5; height: 5; radius: 2.5
                                                    color: cell.isToday && cell.events[index].kind !== "school" ? theme.text : calTab.eventColor(cell.events[index])
                                                }
                                            }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: cell.date.getDate()
                                            font.bold: true
                                            font.pixelSize: Math.min(cell.height * 0.36, Units.gridUnit * 1.05)
                                            color: theme.text
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: cell.width - 4
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            text: cell.sub
                                            font.pixelSize: Math.min(cell.height * 0.2, Units.smallFont)
                                            color: cell.isToday ? theme.subtext1 : theme.subtext0
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Selected day's events ───────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: !calTab.sideEvents
                Layout.fillHeight: calTab.sideEvents
                Layout.preferredWidth: calTab.sideEvents ? Units.gridUnit * 9 : -1
                implicitHeight: eventsCol.implicitHeight + Units.largeSpacing * 2
                radius: Units.gridUnit * 0.75
                color: cardArea.containsMouse ? Qt.lighter(theme.base, 1.12) : theme.base
                border.color: cardArea.containsMouse ? theme.surface1 : theme.surface0
                border.width: 1

                // Clicking anywhere on the card (outside an event) adds an event for the selected day.
                MouseArea {
                    id: cardArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: editor.open(calTab.selectedDate, null)
                }

                ColumnLayout {
                    id: eventsCol
                    anchors.fill: parent
                    anchors.margins: Units.largeSpacing
                    spacing: Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: calTab.sameDay(calTab.selectedDate, calTab.hub.today)
                                  ? "Today"
                                  : Qt.formatDate(calTab.selectedDate, "ddd, MMM d")
                            color: theme.text
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        NavButton {
                            iconName: "plus"
                            implicitHeight: 22
                            onClicked: editor.open(calTab.selectedDate, null)
                        }
                    }
                    Text {
                        visible: calTab.selectedEvents.length === 0
                        text: "No events\nClick to add one"
                        color: theme.overlay0
                    }
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: Units.smallSpacing
                        boundsBehavior: Flickable.StopAtBounds
                        model: calTab.selectedEvents
                        delegate: MouseArea {
                            id: evRow
                            required property var modelData
                            readonly property bool own: modelData.kind === "user"
                            readonly property bool school: modelData.kind === "school"
                            width: ListView.view.width
                            height: evCol.implicitHeight + 6
                            hoverEnabled: true
                            cursorShape: own ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (own) editor.open(calTab.selectedDate, modelData)

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -2
                                radius: 6
                                color: evRow.own && evRow.containsMouse ? theme.surface0 : "transparent"
                            }
                            Rectangle {
                                visible: !evRow.school
                                x: 0; y: 6
                                width: 8; height: 8; radius: 4
                                color: calTab.eventColor(evRow.modelData)
                            }
                            MouseArea { // school deadline: tick it off (kept on this PC only)
                                visible: evRow.school
                                x: -2; y: 2
                                width: 14; height: 14
                                cursorShape: Qt.PointingHandCursor
                                onClicked: calTab.calendar.school.setDone(evRow.modelData.uid, !evRow.modelData.done)
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 4
                                    color: evRow.modelData.done ? theme.school : "transparent"
                                    border.color: theme.school
                                    border.width: 1.5
                                }
                                Icon {
                                    anchors.centerIn: parent
                                    visible: evRow.modelData.done === true
                                    width: 10; height: 10
                                    name: "check"; strokeWidth: 3.5
                                    color: theme.mantle
                                }
                            }
                            ColumnLayout {
                                id: evCol
                                x: 18
                                y: 2
                                width: parent.width - 18
                                spacing: 0
                                opacity: evRow.modelData.done ? 0.5 : 1
                                Text {
                                    Layout.fillWidth: true
                                    text: evRow.modelData.title
                                    font.strikeout: evRow.modelData.done === true
                                    color: theme.text
                                    elide: Text.ElideRight
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: calTab.eventTime(evRow.modelData)
                                          + (evRow.modelData.reminder >= 0 ? "  ·  🔔" : "")
                                    color: theme.subtext0
                                    font.pixelSize: Units.smallFont
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: !!evRow.modelData.description
                                    text: evRow.modelData.description || ""
                                    color: theme.overlay0
                                    font.pixelSize: Units.smallFont
                                    elide: Text.ElideRight
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Covers the whole tab while adding/editing an event.
    EventEditor {
        id: editor
        objectName: "eventEditor"
        anchors.fill: parent
        z: 10
        calendar: calTab.calendar
    }
}
