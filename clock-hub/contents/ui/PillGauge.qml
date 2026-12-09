import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import "mocha.js" as Mocha

// A big vertical capsule that fills from the bottom, with the % inside and a label underneath.
ColumnLayout {
    id: gauge

    property string label
    property string iconName
    property string subText
    property real fraction: 0 // 0..1
    property color accent: Mocha.accent
    property bool highIsGood: false // battery/signal: warn when LOW instead of high

    // Animated copy of fraction that drives the drawing.
    property real shown: Math.max(0, Math.min(1, fraction))
    Behavior on shown { NumberAnimation { duration: Kirigami.Units.longDuration * 2; easing.type: Easing.OutCubic } }

    readonly property color fillColor: highIsGood ? Mocha.levelColor(shown, accent) : Mocha.loadColor(shown, accent)
    onShownChanged: capsule.requestPaint()
    onFillColorChanged: capsule.requestPaint()

    // Equal-width columns regardless of label length
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    Layout.maximumWidth: Number.POSITIVE_INFINITY
    Layout.fillHeight: true
    spacing: Kirigami.Units.smallSpacing

    Item {
        id: capsuleBox
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: Kirigami.Units.gridUnit * 3.4
        Layout.fillHeight: true
        Layout.minimumHeight: Kirigami.Units.gridUnit * 5

        Canvas {
            id: capsule
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            function rgba(c, a) {
                return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + ","
                       + Math.round(c.b * 255) + "," + a + ")";
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const w = width, h = height, r = w / 2;

                // Track
                ctx.beginPath();
                ctx.roundedRect(0, 0, w, h, r, r);
                ctx.fillStyle = Mocha.crust;
                ctx.fill();

                // Fill, clipped to the capsule so the bottom stays perfectly round at any level
                ctx.save();
                ctx.clip();
                const fh = h * gauge.shown;
                if (fh > 0) {
                    const g = ctx.createLinearGradient(0, h - fh, 0, h);
                    g.addColorStop(0, rgba(gauge.fillColor, 1.0));
                    g.addColorStop(1, rgba(gauge.fillColor, 0.45));
                    ctx.fillStyle = g;
                    ctx.fillRect(0, h - fh, w, fh);
                    // Bright "surface" line on top of the liquid
                    ctx.fillStyle = rgba(Qt.lighter(gauge.fillColor, 1.25), 1);
                    ctx.fillRect(0, h - fh, w, Math.min(2, fh));
                }
                ctx.restore();

                // Outline tinted with the accent
                ctx.beginPath();
                ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r - 0.5, r - 0.5);
                ctx.strokeStyle = rgba(gauge.fillColor, 0.35);
                ctx.lineWidth = 1;
                ctx.stroke();
            }
        }

        // Percent + icon, drawn twice: light/accent over the empty part, dark inside the fill.
        // The dark copy is clipped to the fill so the color flips exactly at the liquid line.
        component Overlay: Item {
            id: ov
            property color textColor
            property color iconColor
            width: capsuleBox.width
            height: capsuleBox.height

            PlasmaComponents3.Label {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Kirigami.Units.gridUnit * 0.9
                text: Math.round(gauge.shown * 100) + "%"
                font.pixelSize: Kirigami.Units.gridUnit * 1.05
                font.bold: true
                color: ov.textColor
            }
            Kirigami.Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Kirigami.Units.gridUnit * 0.8
                width: Kirigami.Units.iconSizes.smallMedium
                height: width
                source: gauge.iconName
                isMask: true
                color: ov.iconColor
            }
        }

        Overlay {
            textColor: Mocha.text
            iconColor: gauge.fillColor
        }
        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: parent.height * gauge.shown
            clip: true
            Overlay {
                y: -(capsuleBox.height - parent.height)
                textColor: Mocha.crust
                iconColor: Mocha.crust
            }
        }
    }

    PlasmaComponents3.Label {
        Layout.alignment: Qt.AlignHCenter
        text: gauge.label
        font.bold: true
        color: gauge.fillColor
    }
    PlasmaComponents3.Label {
        Layout.alignment: Qt.AlignHCenter
        text: gauge.subText
        font: Kirigami.Theme.smallFont
        color: Mocha.subtext0
        elide: Text.ElideRight
        Layout.maximumWidth: gauge.width
        visible: text.length > 0
    }
}
