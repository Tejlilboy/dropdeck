import QtQuick

// Small capsule toggle/button (event editor, settings).
MouseArea {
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
        color: chip.selected ? theme.surface1 : chip.containsMouse ? theme.surface0 : theme.crust
        border.color: theme.surface0
    }
    Text {
        id: label
        anchors.centerIn: parent
        text: chip.text
        font.pixelSize: 12
        font.bold: true
        color: chip.selected || chip.containsMouse ? theme.text : theme.subtext0
    }
}
