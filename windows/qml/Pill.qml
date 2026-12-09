import QtQuick
import QtQuick.Window
import "mocha.js" as Mocha
import "units.js" as Units

// Desktop clock: a small black tab grounded on the top edge (same meniscus as the sheet) holding
// a grey "Dec 9,  4:18 AM" pill. Click toggles the sheet. It slides away after 10 s without the
// mouse near it, while the active window covers it, and while the sheet is open
// (clocksheet.py decides; moving the mouse to the top-center brings it back).
Window {
    id: pillWin

    required property QtObject bridge
    signal clicked()

    readonly property int flare: 14
    readonly property int pad: 4
    readonly property int innerRadius: 8
    readonly property bool shown: !bridge.pillHidden && !bridge.sheetOpen
    property date now: new Date()

    width: pill.width + (flare + pad) * 2
    height: pill.height + pad * 2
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

        GroundedShape {
            anchors.fill: parent
            flare: pillWin.flare
            radius: pillWin.innerRadius + pillWin.pad // concentric with the pill
        }

        MouseArea {
            id: area
            anchors.fill: pill
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pillWin.clicked()
        }

        Rectangle {
            id: pill
            x: pillWin.flare + pillWin.pad
            y: pillWin.pad
            width: label.implicitWidth + Units.gridUnit
            height: label.implicitHeight + Units.smallSpacing * 2
            radius: pillWin.innerRadius
            color: area.pressed ? Mocha.surface2 : area.containsMouse ? Mocha.surface1 : Mocha.surface0
            Behavior on color { ColorAnimation { duration: Units.shortDuration } }

            Text {
                id: label
                anchors.centerIn: parent
                text: Qt.formatDate(pillWin.now, "MMM d,") + "  "
                      + Qt.formatTime(pillWin.now, Qt.locale().timeFormat(Locale.ShortFormat))
                font.bold: true
                color: Mocha.text
            }
        }
    }
}
