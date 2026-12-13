import QtQuick
import QtQuick.Layouts
import "units.js" as Units

// Segmented pill control. Tabs are icons; the selected one widens to show its name, and the
// capsule behind it follows. With `reorderable` (customize mode), a tab can be dragged sideways
// to a new place: the others slide aside while it moves, and `moved(from, to)` fires on release.
Rectangle {
    id: switcher

    property var tabs: [] // [{ text, icon }]
    property int currentIndex: 0
    readonly property int count: tabs.length
    readonly property real pad: 3
    readonly property real iconTab: 34
    property bool reorderable: false
    signal moved(int from, int to)

    // Drag state: which tab, how far it has moved, and where it would land.
    property int dragIndex: -1
    property real dragDx: 0
    property real dragWidth: 0
    readonly property int dragTarget: {
        if (dragIndex < 0) return -1;
        const d = rep.itemAt(dragIndex);
        if (!d) return dragIndex;
        const c = d.x + d.width / 2 + dragDx;
        let t = 0;
        for (let j = 0; j < rep.count; j++) {
            const o = rep.itemAt(j);
            if (j !== dragIndex && o && o.x + o.width / 2 < c) t++;
        }
        return t;
    }

    implicitWidth: row.implicitWidth + pad * 2
    implicitHeight: Units.gridUnit * 1.9
    radius: height / 2
    color: theme.crust
    border.color: theme.surface0
    border.width: 1

    Rectangle {
        readonly property Item sel: rep.count > switcher.currentIndex ? rep.itemAt(switcher.currentIndex) : null
        x: switcher.pad + (sel ? sel.x + sel.shift : 0)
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
                readonly property bool dragging: switcher.dragIndex === index
                // How far this tab is drawn from its place: the dragged one follows the mouse, the
                // ones it passes slide over by its width.
                readonly property real shift: dragging ? switcher.dragDx
                    : switcher.dragIndex < 0 ? 0
                    : (index > switcher.dragIndex && index <= switcher.dragTarget) ? -switcher.dragWidth
                    : (index < switcher.dragIndex && index >= switcher.dragTarget) ? switcher.dragWidth : 0
                property real pressX: 0
                transform: Translate { x: seg.shift; Behavior on x { enabled: !seg.dragging; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } } }
                z: dragging ? 1 : 0
                width: selected ? label.implicitWidth + Units.iconSmall + 30 : switcher.iconTab
                height: switcher.height - switcher.pad * 2
                clip: true
                hoverEnabled: true
                preventStealing: true
                cursorShape: switcher.reorderable ? (dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
                onPressed: mouse => pressX = mapToItem(switcher, mouse.x, 0).x
                onPositionChanged: mouse => {
                    if (!switcher.reorderable || !pressed) return;
                    const dx = mapToItem(switcher, mouse.x, 0).x - pressX;
                    if (!dragging && Math.abs(dx) < 6) return;
                    if (!dragging) { switcher.dragWidth = width; switcher.dragIndex = index; }
                    // stay inside the bar
                    switcher.dragDx = Math.max(-x, Math.min(row.width - x - width, dx));
                }
                onReleased: {
                    if (dragging) {
                        const from = index, to = switcher.dragTarget;
                        switcher.dragIndex = -1;
                        switcher.dragDx = 0;
                        if (to !== from) switcher.moved(from, to);
                    } else if (containsMouse) {
                        switcher.currentIndex = index;
                    }
                }
                onCanceled: { switcher.dragIndex = -1; switcher.dragDx = 0; }
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                Rectangle { // the tab being dragged gets its own capsule, above the others
                    anchors.fill: parent
                    visible: seg.dragging
                    radius: height / 2
                    color: theme.surface2
                    border.color: theme.overlay0
                }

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
