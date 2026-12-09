import QtQuick
import QtQuick.Layouts
import "mocha.js" as Mocha
import "units.js" as Units

// Segmented pill control with a sliding mauve capsule behind the active tab.
Rectangle {
    id: switcher

    property var tabs: [] // [{ text, icon }]
    property int currentIndex: 0
    readonly property int count: tabs.length
    readonly property real pad: 3
    readonly property real segmentWidth: (width - pad * 2) / Math.max(1, count)

    implicitWidth: Units.gridUnit * 6 * Math.max(1, count)
    implicitHeight: Units.gridUnit * 1.9
    radius: height / 2
    color: Mocha.crust
    border.color: Mocha.surface0
    border.width: 1

    Rectangle {
        x: switcher.pad + switcher.currentIndex * switcher.segmentWidth
        y: switcher.pad
        width: switcher.segmentWidth
        height: switcher.height - switcher.pad * 2
        radius: height / 2
        color: Mocha.surface1
        Behavior on x { NumberAnimation { duration: Units.longDuration; easing.type: Easing.OutCubic } }
    }

    Row {
        x: switcher.pad
        y: switcher.pad
        Repeater {
            model: switcher.tabs
            delegate: MouseArea {
                id: seg
                required property int index
                required property var modelData
                readonly property bool selected: switcher.currentIndex === index
                readonly property color fg: selected ? Mocha.text : (containsMouse ? Mocha.text : Mocha.subtext0)
                width: switcher.segmentWidth
                height: switcher.height - switcher.pad * 2
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: switcher.currentIndex = index

                RowLayout {
                    anchors.centerIn: parent
                    spacing: Units.smallSpacing
                    Icon {
                        name: seg.modelData.icon
                        color: seg.fg
                        Layout.preferredWidth: Units.iconSmall
                        Layout.preferredHeight: Units.iconSmall
                    }
                    Text {
                        text: seg.modelData.text
                        font.bold: true
                        color: seg.fg
                        Behavior on color { ColorAnimation { duration: Units.shortDuration } }
                    }
                }
            }
        }
    }
}
