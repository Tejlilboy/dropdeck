import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import "mocha.js" as Mocha

// Segmented pill control with a sliding mauve capsule behind the active tab.
Rectangle {
    id: switcher

    property var tabs: [] // [{ text, icon }]
    property int currentIndex: 0
    readonly property int count: tabs.length
    readonly property real pad: 3
    readonly property real segmentWidth: (width - pad * 2) / Math.max(1, count)

    implicitWidth: Kirigami.Units.gridUnit * 6 * Math.max(1, count)
    implicitHeight: Kirigami.Units.gridUnit * 1.9
    radius: height / 2
    color: Mocha.crust
    border.color: Mocha.surface0
    border.width: 1

    Rectangle {
        id: thumb
        x: switcher.pad + switcher.currentIndex * switcher.segmentWidth
        y: switcher.pad
        width: switcher.segmentWidth
        height: switcher.height - switcher.pad * 2
        radius: height / 2
        color: Mocha.accent
        Behavior on x { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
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
                width: switcher.segmentWidth
                height: switcher.height - switcher.pad * 2
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: switcher.currentIndex = index

                RowLayout {
                    anchors.centerIn: parent
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: seg.modelData.icon
                        isMask: true
                        color: seg.selected ? Mocha.crust : (seg.containsMouse ? Mocha.text : Mocha.subtext0)
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                    PlasmaComponents3.Label {
                        text: seg.modelData.text
                        font.bold: true
                        color: seg.selected ? Mocha.crust : (seg.containsMouse ? Mocha.text : Mocha.subtext0)
                        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                    }
                }
            }
        }
    }
}
