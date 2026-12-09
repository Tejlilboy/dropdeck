import QtQuick
import QtQuick.Layouts
import "mocha.js" as Mocha
import "units.js" as Units

// One line of the stats card: icon, label, value, and an optional usage bar.
ColumnLayout {
    id: row

    property string iconName
    property string label
    property string valueText
    property real fraction: -1 // 0..1; negative hides the bar
    property color accent: Mocha.lavender

    readonly property real f: Math.max(0, Math.min(1, fraction))

    Layout.fillWidth: true
    spacing: Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true

        Icon {
            name: row.iconName
            color: row.accent
            Layout.preferredWidth: Units.iconSmall
            Layout.preferredHeight: Units.iconSmall
        }
        Text {
            text: row.label
            color: Mocha.subtext1
            Layout.fillWidth: true
        }
        Text {
            text: row.valueText
            color: Mocha.text
            font.bold: true
        }
    }

    Rectangle {
        visible: row.fraction >= 0
        Layout.fillWidth: true
        implicitHeight: Units.smallSpacing * 1.5
        radius: height / 2
        color: Mocha.crust

        Rectangle {
            width: parent.width * row.f
            height: parent.height
            radius: parent.radius
            color: Mocha.loadColor(row.f, row.accent)
            Behavior on width { NumberAnimation { duration: Units.longDuration; easing.type: Easing.OutCubic } }
        }
    }
}
