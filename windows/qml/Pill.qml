import QtQuick
import QtQuick.Window
import "mocha.js" as Mocha
import "units.js" as Units

// Desktop clock: a small tab grounded on the top edge (same meniscus as the sheet) holding the
// mauve "Dec 9,  4:18 AM" pill. Click toggles the sheet. Hidden while the active window covers
// it (maximized/fullscreen apps) and while the sheet is open.
Window {
    id: pillWin

    required property QtObject bridge

    readonly property int flare: 14
    readonly property int pad: 4
    readonly property int innerRadius: 8
    property date now: new Date()

    width: pill.width + (flare + pad) * 2
    height: pill.height + pad * 2
    x: bridge.screenRect.x + Math.round((bridge.screenRect.width - width) / 2)
    y: bridge.screenRect.y
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: !bridge.pillHidden && !bridge.sheetOpen
    title: "Clock"

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: pillWin.now = new Date()
    }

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
        onClicked: pillWin.bridge.toggle()
    }

    Rectangle {
        id: pill
        x: pillWin.flare + pillWin.pad
        y: pillWin.pad
        width: label.implicitWidth + Units.gridUnit
        height: label.implicitHeight + Units.smallSpacing * 2
        radius: pillWin.innerRadius
        color: Qt.rgba(base.r, base.g, base.b, area.containsMouse ? 1.0 : 0.8)
        Behavior on color { ColorAnimation { duration: Units.shortDuration } }

        readonly property color base: Mocha.mauve

        Text {
            id: label
            anchors.centerIn: parent
            text: Qt.formatDate(pillWin.now, "MMM d,") + "  "
                  + Qt.formatTime(pillWin.now, Qt.locale().timeFormat(Locale.ShortFormat))
            font.bold: true
            color: Mocha.crust
        }
    }
}
