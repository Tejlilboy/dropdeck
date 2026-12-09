import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

// The pill in the panel: "Dec 9,  2:00 AM".
// Click opens the clock sheet hosted by the searchbar app (grounded to the top edge).
// If that app isn't running, it falls back to the normal Plasma popup.
MouseArea {
    id: compact

    required property var hub
    property bool wasExpanded: false

    Layout.minimumWidth: pill.width
    Layout.preferredWidth: pill.width

    hoverEnabled: true
    // Remember state at press time: the popup auto-closes on focus loss before the click lands.
    onPressed: wasExpanded = hub.expanded
    onClicked: {
        if (wasExpanded) {
            hub.expanded = false;
        } else {
            sheetCmd.connectSource("qdbus6 local.searchbar / local.searchbar.toggleClock");
        }
    }

    P5Support.DataSource {
        id: sheetCmd
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source);
            // Fallback to the built-in popup if the app isn't running or its sheet failed to load.
            if (data["exit code"] !== 0 || String(data["stdout"]).trim() !== "true") {
                compact.hub.expanded = true;
            }
        }
    }

    Rectangle {
        id: pill
        anchors.centerIn: parent
        width: label.implicitWidth + Kirigami.Units.gridUnit
        height: Math.min(compact.height, label.implicitHeight + Kirigami.Units.smallSpacing * 2)
        radius: Kirigami.Units.cornerRadius

        readonly property color base: Kirigami.Theme.highlightColor
        color: Qt.rgba(base.r, base.g, base.b, compact.hub.expanded || compact.containsMouse ? 1.0 : 0.8)
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }

        PlasmaComponents3.Label {
            id: label
            anchors.centerIn: parent
            text: Qt.formatDate(compact.hub.now, "MMM d,") + "  "
                  + Qt.formatTime(compact.hub.now, Qt.locale().timeFormat(Locale.ShortFormat))
            font.bold: true
            color: Kirigami.Theme.highlightedTextColor
        }
    }
}
