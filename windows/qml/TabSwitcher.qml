import QtQuick
import QtQuick.Layouts
import "units.js" as Units

// Segmented pill control. Tabs are icons; the selected one widens to show its name, and the
// capsule behind it follows.
Rectangle {
    id: switcher

    property var tabs: [] // [{ text, icon }]
    property int currentIndex: 0
    readonly property int count: tabs.length
    readonly property real pad: 3
    readonly property real iconTab: 34

    implicitWidth: row.implicitWidth + pad * 2
    implicitHeight: Units.gridUnit * 1.9
    radius: height / 2
    color: theme.crust
    border.color: theme.surface0
    border.width: 1

    Rectangle {
        readonly property Item sel: rep.count > switcher.currentIndex ? rep.itemAt(switcher.currentIndex) : null
        x: switcher.pad + (sel ? sel.x : 0)
        y: switcher.pad
        width: sel ? sel.width : 0
        height: switcher.height - switcher.pad * 2
        radius: height / 2
        color: theme.surface1
    }

    Row {
        id: row
        x: switcher.pad
        y: switcher.pad
        Repeater {
            id: rep
            model: switcher.tabs
            delegate: MouseArea {
                id: seg
                required property int index
                required property var modelData
                readonly property bool selected: switcher.currentIndex === index
                readonly property color fg: selected || containsMouse ? theme.text : theme.subtext0
                width: selected ? label.implicitWidth + Units.iconSmall + 30 : switcher.iconTab
                height: switcher.height - switcher.pad * 2
                clip: true
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: switcher.currentIndex = index
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                Icon {
                    id: icon
                    x: seg.selected ? 12 : (switcher.iconTab - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Units.iconSmall
                    height: Units.iconSmall
                    name: seg.modelData.icon
                    color: seg.fg
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                }
                Text {
                    id: label
                    x: icon.x + icon.width + 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: seg.modelData.text
                    font.bold: true
                    color: seg.fg
                    opacity: seg.selected ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
            }
        }
    }
}
