import QtQuick
import QtQuick.Window
import "mocha.js" as Mocha
import "units.js" as Units

// Desktop clock: a flat grey "Dec 9,  4:18 AM" tab flush with the top screen edge (no meniscus).
// Click toggles the sheet. It slides away after 10 s without the
// mouse near it, while the active window covers it, and while the sheet is open
// (dropdeck.py decides; moving the mouse to the top-center brings it back).
// With Auto hide off it stays, except while a fullscreen app is in front.
Window {
    id: pillWin

    required property QtObject bridge
    signal clicked()

    readonly property int radius: 8
    readonly property bool shown: !bridge.pillHidden && !bridge.sheetOpen
    property date now: new Date()

    width: label.implicitWidth + Units.gridUnit
    height: label.implicitHeight + Units.smallSpacing * 3
    x: bridge.screenRect.x + Math.round((bridge.screenRect.width - width) / 2)
    y: bridge.screenRect.y
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: shown || body.y > -height
    title: "Clock"

    // Ticks once a minute, on the minute: the pill shows no seconds.
    Timer {
        running: true
        interval: 60050 - Date.now() % 60000
        onTriggered: {
            pillWin.now = new Date();
            interval = 60050 - Date.now() % 60000;
            start();
        }
    }
    onShownChanged: if (shown) now = new Date()

    Item {
        id: body
        width: pillWin.width
        height: pillWin.height
        y: pillWin.shown ? 0 : -pillWin.height
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pillWin.clicked()
        }

        // Flush with the screen edge: square top corners, rounded bottom ones.
        Rectangle {
            id: pill
            anchors.fill: parent
            radius: pillWin.radius
            color: area.pressed ? theme.surface1 : area.containsMouse ? theme.surface0 : theme.mantle
            border.color: theme.surface1
            border.width: 1
            Behavior on color { ColorAnimation { duration: Units.shortDuration } }

            // Squares off the top corners and hides the top border (it meets the screen edge).
            Rectangle {
                x: 1
                width: parent.width - 2
                height: pillWin.radius
                color: parent.color
            }

            Text {
                id: label
                anchors.centerIn: parent
                text: Qt.formatDate(pillWin.now, "MMM d,") + "  "
                      + Qt.formatTime(pillWin.now, (appSettings.use24h ? "HH:mm" : "h:mm AP"))
                font.bold: true
                color: theme.text
            }
        }
    }
}
