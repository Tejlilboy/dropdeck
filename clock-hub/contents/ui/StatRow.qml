import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import "mocha.js" as Mocha

// One line of the stats page: icon, label, value, and an optional usage bar.
ColumnLayout {
    id: row

    property string iconName
    property string label
    property string valueText
    property real fraction: -1 // 0..1; negative hides the bar
    property color accent: Mocha.lavender

    readonly property real f: Math.max(0, Math.min(1, fraction))

    Layout.fillWidth: true
    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true

        Kirigami.Icon {
            source: row.iconName
            isMask: true
            color: row.accent
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
        }
        PlasmaComponents3.Label {
            text: row.label
            color: Mocha.subtext1
            Layout.fillWidth: true
        }
        PlasmaComponents3.Label {
            text: row.valueText
            color: Mocha.text
            font.bold: true
        }
    }

    Rectangle {
        visible: row.fraction >= 0
        Layout.fillWidth: true
        implicitHeight: Kirigami.Units.smallSpacing * 1.5
        radius: height / 2
        color: Mocha.crust

        Rectangle {
            width: parent.width * row.f
            height: parent.height
            radius: parent.radius
            color: Mocha.loadColor(row.f, row.accent)
            Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
        }
    }
}
