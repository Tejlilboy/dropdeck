import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "mocha.js" as Mocha

// Colour wheel for one theme colour: hue around the ring, saturation from the centre out,
// brightness on the bar beside it. Changes apply live (throttled); Done or Esc closes it.
Rectangle {
    id: picker

    property string role
    property string title
    property real hue: 0
    property real sat: 0
    property real val: 1
    readonly property color current: Qt.hsva(hue, sat, val, 1)
    readonly property string hex: current.toString().toLowerCase()

    signal finished()

    visible: false
    radius: 12
    color: theme.base
    border.color: theme.surface1

    function openFor(role, title, value) {
        picker.role = role;
        picker.title = title;
        setFrom(value);
        visible = true;
        forceActiveFocus();
    }
    function setFrom(value) {
        const c = Qt.color(value);
        if (c.hsvHue >= 0) hue = c.hsvHue; // grey has no hue; keep the last one
        sat = c.hsvSaturation;
        val = c.hsvValue;
        hexField.text = hex;
    }
    function close() {
        if (!visible) return;
        applyNow();
        visible = false;
        finished();
    }

    // Writing the theme on every mouse move would restyle the whole deck 60 times a second.
    function changed() {
        hexField.text = hex;
        if (!applyTimer.running) applyTimer.start();
    }
    function applyNow() {
        applyTimer.stop();
        if (role !== "") theme.setColor(role, hex);
    }
    Timer { id: applyTimer; interval: 60; onTriggered: picker.applyNow() }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            close();
            event.accepted = true;
        }
    }
    MouseArea { anchors.fill: parent; onWheel: w => w.accepted = true } // keep clicks off what's under it

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: picker.title.toUpperCase()
                font.bold: true
                font.pixelSize: 12
                color: theme.subtext0
            }
            NavButton { iconName: "x"; onClicked: picker.close() }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 14

            // ---- Hue and saturation ----
            Item {
                id: wheel
                readonly property real r: 72
                Layout.preferredWidth: r * 2
                Layout.preferredHeight: r * 2

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { // hue, counter-clockwise from 3 o'clock
                        strokeColor: "transparent"
                        fillGradient: ConicalGradient {
                            centerX: wheel.r; centerY: wheel.r; angle: 0
                            GradientStop { position: 0 / 6; color: "#ff0000" }
                            GradientStop { position: 1 / 6; color: "#ffff00" }
                            GradientStop { position: 2 / 6; color: "#00ff00" }
                            GradientStop { position: 3 / 6; color: "#00ffff" }
                            GradientStop { position: 4 / 6; color: "#0000ff" }
                            GradientStop { position: 5 / 6; color: "#ff00ff" }
                            GradientStop { position: 6 / 6; color: "#ff0000" }
                        }
                        PathAngleArc { centerX: wheel.r; centerY: wheel.r; radiusX: wheel.r; radiusY: wheel.r; startAngle: 0; sweepAngle: 360 }
                    }
                    ShapePath { // white in the middle = no saturation
                        strokeColor: "transparent"
                        fillGradient: RadialGradient {
                            centerX: wheel.r; centerY: wheel.r; centerRadius: wheel.r
                            focalX: wheel.r; focalY: wheel.r
                            GradientStop { position: 0; color: "#ffffffff" }
                            GradientStop { position: 1; color: "#00ffffff" }
                        }
                        PathAngleArc { centerX: wheel.r; centerY: wheel.r; radiusX: wheel.r; radiusY: wheel.r; startAngle: 0; sweepAngle: 360 }
                    }
                }
                Rectangle { // brightness
                    anchors.fill: parent
                    radius: wheel.r
                    color: "black"
                    opacity: 1 - picker.val
                }
                Rectangle {
                    anchors.fill: parent
                    radius: wheel.r
                    color: "transparent"
                    border.color: theme.surface1
                }
                Rectangle { // marker
                    readonly property real a: picker.hue * 2 * Math.PI
                    width: 14; height: 14; radius: 7
                    x: wheel.r + Math.cos(a) * picker.sat * wheel.r - 7
                    y: wheel.r - Math.sin(a) * picker.sat * wheel.r - 7
                    color: picker.current
                    border.color: picker.val > 0.6 ? "#000000" : "#ffffff"
                    border.width: 2
                }
                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    cursorShape: Qt.CrossCursor
                    function pick(mx, my) {
                        const dx = mx - wheel.r, dy = wheel.r - my;
                        let a = Math.atan2(dy, dx) / (2 * Math.PI);
                        if (a < 0) a += 1;
                        picker.hue = a;
                        picker.sat = Math.min(1, Math.sqrt(dx * dx + dy * dy) / wheel.r);
                        if (picker.val < 0.05) picker.val = 1; // picking a colour on a black wheel shows nothing
                        picker.changed();
                    }
                    onPressed: mouse => pick(mouse.x, mouse.y)
                    onPositionChanged: mouse => pick(mouse.x, mouse.y)
                    onReleased: picker.applyNow()
                }
            }

            // ---- Brightness ----
            Item {
                Layout.preferredWidth: 16
                Layout.preferredHeight: wheel.r * 2
                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    border.color: theme.surface1
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.hsva(picker.hue, picker.sat, 1, 1) }
                        GradientStop { position: 1; color: "#000000" }
                    }
                }
                Rectangle {
                    x: -3
                    width: parent.width + 6; height: 6; radius: 3
                    y: (1 - picker.val) * (parent.height - height)
                    color: "transparent"
                    border.color: theme.text
                    border.width: 2
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    preventStealing: true
                    cursorShape: Qt.SizeVerCursor
                    function pick(my) {
                        picker.val = Math.max(0, Math.min(1, 1 - (my - 4) / (height - 8)));
                        picker.changed();
                    }
                    onPressed: mouse => pick(mouse.y)
                    onPositionChanged: mouse => pick(mouse.y)
                    onReleased: picker.applyNow()
                    onWheel: wheel => {
                        picker.val = Math.max(0, Math.min(1, picker.val + (wheel.angleDelta.y > 0 ? 0.04 : -0.04)));
                        picker.changed();
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 15
                color: picker.current
                border.color: theme.overlay0
            }
            Field {
                id: hexField
                Layout.fillWidth: true
                invalid: text.trim() !== "" && !/^#?[0-9a-fA-F]{6}$/.test(text.trim())
                function commit() {
                    let v = text.trim();
                    if (/^[0-9a-fA-F]{6}$/.test(v)) v = "#" + v;
                    if (/^#[0-9a-fA-F]{6}$/.test(v)) { picker.setFrom(v); picker.applyNow(); }
                    else text = picker.hex;
                }
                onAccepted: commit()
                onEditingFinished: commit()
            }
            Chip { text: "Done"; selected: true; onClicked: picker.close() }
        }
    }
}
