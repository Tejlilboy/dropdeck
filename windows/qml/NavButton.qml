import QtQuick
import "mocha.js" as Mocha
import "units.js" as Units

// Small Mocha pill button: either an icon (round) or a text label (capsule).
MouseArea {
    id: btn

    property string iconName
    property string label

    implicitHeight: Units.gridUnit * 1.6
    implicitWidth: label.length > 0 ? text.implicitWidth + Units.gridUnit : implicitHeight
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: btn.pressed ? Mocha.surface1 : btn.containsMouse ? Mocha.surface0 : Mocha.crust
        border.color: Mocha.surface0
        border.width: 1
        Behavior on color { ColorAnimation { duration: Units.shortDuration } }
    }

    Icon {
        visible: btn.label.length === 0
        anchors.centerIn: parent
        width: Units.iconSmall
        height: width
        name: btn.iconName
        strokeWidth: 2.5
        color: btn.containsMouse ? Mocha.accent : Mocha.subtext1
    }

    Text {
        id: text
        visible: btn.label.length > 0
        anchors.centerIn: parent
        text: btn.label
        font.bold: true
        color: btn.containsMouse ? Mocha.text : Mocha.subtext1
    }
}
