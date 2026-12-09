import QtQuick
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import "mocha.js" as Mocha

// Small Mocha pill button: either an icon (round) or a text label (capsule).
MouseArea {
    id: btn

    property string iconName
    property string label

    implicitHeight: Kirigami.Units.gridUnit * 1.6
    implicitWidth: label.length > 0 ? text.implicitWidth + Kirigami.Units.gridUnit : implicitHeight
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: btn.pressed ? Mocha.surface1 : btn.containsMouse ? Mocha.surface0 : Mocha.crust
        border.color: Mocha.surface0
        border.width: 1
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
    }

    Kirigami.Icon {
        visible: btn.label.length === 0
        anchors.centerIn: parent
        width: Kirigami.Units.iconSizes.small
        height: width
        source: btn.iconName
        isMask: true
        color: btn.containsMouse ? Mocha.accent : Mocha.subtext1
    }

    PlasmaComponents3.Label {
        id: text
        visible: btn.label.length > 0
        anchors.centerIn: parent
        text: btn.label
        font.bold: true
        color: btn.containsMouse ? Mocha.accent : Mocha.subtext1
    }
}
