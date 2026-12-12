import QtQuick

// Thin rounded bar: a progress bar, or a slider when `interactive` (click or drag; emits moved()
// continuously and released() at the end).
Item {
    id: bar

    property real value: 0                 // 0..1
    property bool interactive: false
    property color fillColor: theme.text
    property color trackColor: theme.surface0
    readonly property bool dragging: mouse.pressed
    readonly property real shown: dragging ? dragValue : Math.max(0, Math.min(1, value))
    property real dragValue: 0
    signal moved(real value)
    signal released(real value)

    implicitHeight: 16
    implicitWidth: 120

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: mouse.containsMouse || bar.dragging ? 6 : 4
        radius: height / 2
        color: bar.trackColor
        Behavior on height { NumberAnimation { duration: 100 } }
        Rectangle {
            width: Math.max(track.height, track.width * bar.shown)
            height: parent.height
            radius: parent.radius
            color: bar.fillColor
            visible: bar.shown > 0
        }
    }
    Rectangle {
        visible: bar.interactive && (mouse.containsMouse || bar.dragging)
        width: 12; height: 12; radius: 6
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(bar.width - width, bar.width * bar.shown - width / 2))
        color: bar.fillColor
        border.color: theme.mantle
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: bar.interactive
        hoverEnabled: true
        cursorShape: bar.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        preventStealing: true
        function at(x) { return Math.max(0, Math.min(1, x / bar.width)); }
        onPressed: m => { bar.dragValue = at(m.x); bar.moved(bar.dragValue); }
        onPositionChanged: m => { if (pressed) { bar.dragValue = at(m.x); bar.moved(bar.dragValue); } }
        onReleased: m => bar.released(at(m.x))
        onWheel: w => {
            const v = Math.max(0, Math.min(1, bar.value + (w.angleDelta.y > 0 ? 0.05 : -0.05)));
            bar.moved(v); bar.released(v);
        }
    }
}
