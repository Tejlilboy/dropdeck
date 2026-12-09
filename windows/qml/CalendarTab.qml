import QtQuick
import QtQuick.Layouts
import "mocha.js" as Mocha
import "units.js" as Units

// Mocha month calendar: ISO week numbers, Julian dates under each day, US holidays.
// Click a day to see its events on the right; scroll the grid to change month.
ColumnLayout {
    id: calTab

    required property var hub          // { now, today, expanded }
    required property QtObject calendar // bridge.calendar: holidays(year) -> { "yyyy-MM-dd": [{title, federal}] }
    property bool sideEvents: false

    property date selectedDate: hub.today
    property int year: hub.today.getFullYear()
    property int month: hub.today.getMonth() // 0-based
    property var holidayCache: ({})          // year -> map from calendar.holidays()

    readonly property int firstDay: Qt.locale().firstDayOfWeek % 7 // 0 = Sunday
    readonly property var cells: buildCells(year, month)
    readonly property var selectedEvents: eventsFor(selectedDate, holidayCache)

    spacing: Units.largeSpacing

    function pad2(n) { return n < 10 ? "0" + n : "" + n; }
    function iso(d) { return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()); }
    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }
    function eventsFor(d, cache) {
        const y = cache[d.getFullYear()];
        return (y && y[iso(d)]) || [];
    }
    function eventColor(ev) { return ev.federal ? Mocha.mauve : Mocha.teal; }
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
            if (!(y in c)) { c[y] = calendar.holidays(y); changed = true; }
        }
        if (changed) holidayCache = c;
    }
    onYearChanged: loadYears()
    Component.onCompleted: loadYears()

    Connections {
        target: calTab.hub
        function onExpandedChanged() { if (calTab.hub.expanded) calTab.resetToToday(); }
    }

    // ── Header: month + navigation ──────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: Units.smallSpacing

        Text {
            text: Qt.locale().standaloneMonthName(calTab.month)
            color: Mocha.text
            font.bold: true
            font.pixelSize: Units.gridUnit * 1.05
        }
        Text {
            text: calTab.year
            color: Mocha.overlay0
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
                        color: weekday === 0 || weekday === 6 ? Mocha.pink : Mocha.subtext0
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
                            color: Mocha.overlay0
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
                                readonly property var events: calTab.eventsFor(date, calTab.holidayCache)
                                readonly property string sub: events.length ? events[0].title : String(calTab.julianDay(date))

                                width: grid.cellWidth
                                height: grid.cellHeight
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    calTab.selectedDate = date;
                                    if (!inMonth) calTab.goTo(date.getFullYear(), date.getMonth());
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(width, height) * 0.3
                                    color: cell.isToday ? Mocha.mauve
                                         : cell.isSelected ? Mocha.surface0
                                         : cell.containsMouse ? Qt.rgba(0.27, 0.28, 0.35, 0.55)
                                         : "transparent"
                                    border.width: cell.isSelected && !cell.isToday ? 1.5 : 0
                                    border.color: Mocha.mauve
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
                                                color: cell.isToday ? Mocha.crust : calTab.eventColor(cell.events[index])
                                            }
                                        }
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: cell.date.getDate()
                                        font.bold: true
                                        font.pixelSize: Math.min(cell.height * 0.36, Units.gridUnit * 1.05)
                                        color: cell.isToday ? Mocha.crust : Mocha.text
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: cell.width - 4
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        text: cell.sub
                                        font.pixelSize: Math.min(cell.height * 0.2, Units.smallFont)
                                        color: cell.isToday ? Mocha.mantle : Mocha.subtext0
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
            color: Mocha.base
            border.color: Mocha.surface0
            border.width: 1

            ColumnLayout {
                id: eventsCol
                anchors.fill: parent
                anchors.margins: Units.largeSpacing
                spacing: Units.smallSpacing

                Text {
                    text: calTab.sameDay(calTab.selectedDate, calTab.hub.today)
                          ? "Today"
                          : Qt.formatDate(calTab.selectedDate, "dddd, MMMM d")
                    color: Mocha.mauve
                    font.bold: true
                }
                Text {
                    visible: calTab.selectedEvents.length === 0
                    text: "No events"
                    color: Mocha.overlay0
                }
                Repeater {
                    model: calTab.selectedEvents
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Units.smallSpacing
                        Rectangle {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 5
                            width: 8; height: 8; radius: 4
                            color: calTab.eventColor(modelData)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.title
                            color: Mocha.text
                            elide: Text.ElideRight
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
