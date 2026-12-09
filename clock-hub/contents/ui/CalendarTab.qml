import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.calendar as PlasmaCalendar
import "mocha.js" as Mocha

// Mocha-styled month calendar built on Plasma's calendar backend, so it keeps the same
// plugins as the stock clock: Julian alternate dates, astronomical events, holidays.
// Click a day to see its events below; scroll the grid to change month.
ColumnLayout {
    id: calTab

    required property var hub
    property date selectedDate: hub.today
    // Put the events card to the right of the grid instead of below it (for wide layouts).
    property bool sideEvents: false
    // Bumped whenever plugin data arrives, so the events card refreshes.
    property int dataRev: 0
    readonly property var selectedEvents: eventsFor(selectedDate, dataRev + cal.month + cal.year)

    spacing: Kirigami.Units.largeSpacing

    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }
    // `_dep` only forces re-evaluation when data may have changed.
    function eventsFor(date, _dep) {
        const d = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 12);
        return cal.daysModel.eventsForDate(d) || [];
    }
    function eventColor(ev, i) {
        if (ev.eventColor && ev.eventColor.length > 0) {
            return ev.eventColor;
        }
        return [Mocha.accent, Mocha.peach, Mocha.teal, Mocha.pink][i % 4];
    }

    PlasmaCalendar.EventPluginsManager {
        id: plugins
        enabledPlugins: ["alternatecalendar", "astronomicalevents", "holidaysevents"]
        onDataReady: Qt.callLater(() => calTab.dataRev++)
        onEventModified: Qt.callLater(() => calTab.dataRev++)
        onEventRemoved: Qt.callLater(() => calTab.dataRev++)
    }

    Connections {
        target: cal.daysModel
        function onAgendaUpdated() { calTab.dataRev++; }
    }

    PlasmaCalendar.Calendar {
        id: cal
        days: 7
        weeks: 6
        firstDayOfWeek: Qt.locale().firstDayOfWeek
        today: calTab.hub.today
        Component.onCompleted: daysModel.setPluginsManager(plugins)
    }

    Connections {
        target: calTab.hub
        function onExpandedChanged() {
            if (calTab.hub.expanded) {
                cal.resetToToday();
                calTab.selectedDate = calTab.hub.today;
            }
        }
    }

    // ── Header: month + navigation ──────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents3.Label {
            text: cal.monthName
            color: Mocha.text
            font.bold: true
            font.pixelSize: Kirigami.Units.gridUnit * 1.05
        }
        PlasmaComponents3.Label {
            text: cal.year
            color: Mocha.overlay0
            font.bold: true
            font.pixelSize: Kirigami.Units.gridUnit * 1.05
        }
        Item { Layout.fillWidth: true }

        NavButton { iconName: "go-previous-symbolic"; onClicked: cal.previousMonth() }
        NavButton {
            label: "Today"
            onClicked: {
                cal.resetToToday();
                calTab.selectedDate = calTab.hub.today;
            }
        }
        NavButton { iconName: "go-next-symbolic"; onClicked: cal.nextMonth() }
    }

    // Grid + events: events sit below (narrow) or to the right (sideEvents).
    GridLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        columns: calTab.sideEvents ? 2 : 1
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.largeSpacing

            // ── Weekday names ───────────────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: grid.spacing

                Item { Layout.preferredWidth: weekCol.width }
                Repeater {
                    model: 7
                    delegate: PlasmaComponents3.Label {
                        required property int index
                        readonly property int weekday: (cal.firstDayOfWeek + index) % 7 // 0=Sun..6=Sat
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        horizontalAlignment: Text.AlignHCenter
                        text: Qt.locale().dayName(weekday, Locale.ShortFormat)
                        color: weekday === 0 || weekday === 6 ? Mocha.pink : Mocha.subtext0
                        font.bold: true
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    }
                }
            }

            // ── Week numbers + day grid ─────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: grid.spacing

                Column {
                    id: weekCol
                    Layout.fillHeight: true
                    width: Kirigami.Units.gridUnit * 1.4
                    spacing: grid.spacing
                    Repeater {
                        model: cal.weeksModel
                        delegate: PlasmaComponents3.Label {
                            required property var modelData
                            width: weekCol.width
                            height: grid.cellHeight
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: modelData
                            color: Mocha.overlay0
                            font.italic: true
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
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
                            if (event.angleDelta.y > 0) cal.previousMonth();
                            else if (event.angleDelta.y < 0) cal.nextMonth();
                        }
                    }

                    Grid {
                        id: grid
                        columns: 7
                        spacing: Kirigami.Units.smallSpacing
                        readonly property real cellWidth: (gridArea.width - spacing * 6) / 7
                        readonly property real cellHeight: (gridArea.height - spacing * 5) / 6

                        Repeater {
                            model: cal.daysModel
                            delegate: MouseArea {
                                id: cell
                                required property var model

                                readonly property date date: new Date(model.yearNumber, model.monthNumber - 1, model.dayNumber)
                                readonly property bool isToday: calTab.sameDay(date, calTab.hub.today)
                                readonly property bool isSelected: calTab.sameDay(date, calTab.selectedDate)
                                readonly property var events: model.eventCount > 0 ? calTab.eventsFor(date, model.eventCount) : []
                                readonly property string sub: model.subDayLabel
                                                              || (model.alternateDayNumber !== undefined ? String(model.alternateDayNumber) : "")

                                width: grid.cellWidth
                                height: grid.cellHeight
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    calTab.selectedDate = date;
                                    if (!model.isCurrent) {
                                        cal.goToYearAndMonth(model.yearNumber, model.monthNumber);
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(width, height) * 0.3
                                    color: cell.isToday ? Mocha.accent
                                         : cell.isSelected ? Mocha.surface0
                                         : cell.containsMouse ? Qt.rgba(0.27, 0.28, 0.35, 0.55)
                                         : "transparent"
                                    border.width: cell.isSelected && !cell.isToday ? 1.5 : 0
                                    border.color: Mocha.accent
                                    Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                                }

                                Column {
                                    anchors.centerIn: parent
                                    opacity: cell.model.isCurrent ? 1 : 0.35
                                    spacing: 0

                                    // Event dots
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        height: 5
                                        spacing: 3
                                        Repeater {
                                            model: Math.min(cell.events.length, 3)
                                            delegate: Rectangle {
                                                required property int index
                                                width: 5; height: 5; radius: 2.5
                                                color: cell.isToday ? Mocha.crust : calTab.eventColor(cell.events[index], index)
                                            }
                                        }
                                    }
                                    PlasmaComponents3.Label {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: cell.model.dayNumber
                                        font.bold: true
                                        font.pixelSize: Math.min(cell.height * 0.36, Kirigami.Units.gridUnit * 1.05)
                                        color: cell.isToday ? Mocha.crust : Mocha.text
                                    }
                                    PlasmaComponents3.Label {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: cell.width - 4
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        text: cell.sub
                                        visible: text.length > 0
                                        font.pixelSize: Math.min(cell.height * 0.2, Kirigami.Theme.smallFont.pixelSize)
                                        color: cell.isToday ? Mocha.mantle : Mocha.subtext0
                                    }
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }
        }

        // ── Selected day's events ───────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: !calTab.sideEvents
            Layout.fillHeight: calTab.sideEvents
            Layout.preferredWidth: calTab.sideEvents ? Kirigami.Units.gridUnit * 9 : -1
            implicitHeight: eventsCol.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: Kirigami.Units.gridUnit * 0.75
            color: Mocha.base
            border.color: Mocha.surface0
            border.width: 1

            ColumnLayout {
                id: eventsCol
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Label {
                    text: calTab.sameDay(calTab.selectedDate, calTab.hub.today)
                          ? "Today"
                          : Qt.formatDate(calTab.selectedDate, "dddd, MMMM d")
                    color: Mocha.accent
                    font.bold: true
                }
                PlasmaComponents3.Label {
                    visible: calTab.selectedEvents.length === 0
                    text: "No events"
                    color: Mocha.overlay0
                }
                Repeater {
                    model: Math.min(calTab.selectedEvents.length, calTab.sideEvents ? 8 : 3)
                    delegate: RowLayout {
                        required property int index
                        readonly property var ev: calTab.selectedEvents[index]
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: calTab.eventColor(ev, index)
                        }
                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            text: ev.title
                            color: Mocha.text
                            elide: Text.ElideRight
                            wrapMode: calTab.sideEvents ? Text.Wrap : Text.NoWrap
                            maximumLineCount: 2
                        }
                        PlasmaComponents3.Label {
                            visible: !ev.isAllDay
                            text: Qt.formatTime(ev.startDateTime, Qt.locale().timeFormat(Locale.ShortFormat))
                            color: Mocha.subtext0
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
