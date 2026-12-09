import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import "mocha.js" as Mocha

// The popup: a rounded Mocha card holding a header with a pill tab switcher and the active page.
// Left/Right arrows (or Ctrl+Tab / Ctrl+Shift+Tab) cycle tabs; the last tab is saved to config.
Item {
    id: full

    required property var hub

    Layout.minimumWidth: Kirigami.Units.gridUnit * 22
    Layout.preferredWidth: Kirigami.Units.gridUnit * 26
    Layout.minimumHeight: Kirigami.Units.gridUnit * 22
    Layout.preferredHeight: Kirigami.Units.gridUnit * 26

    function cycle(step) {
        tabs.currentIndex = (tabs.currentIndex + step + tabs.count) % tabs.count;
    }

    Shortcut {
        sequences: ["Right", StandardKey.NextChild]
        enabled: full.hub.expanded
        onActivated: full.cycle(1)
    }
    Shortcut {
        sequences: ["Left", StandardKey.PreviousChild]
        enabled: full.hub.expanded
        onActivated: full.cycle(-1)
    }

    // The rounded square
    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.gridUnit
        color: Mocha.mantle
        border.color: Mocha.surface0
        border.width: 1
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 1.5
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents3.Label {
                    text: Qt.formatDate(full.hub.today, "dddd")
                    color: Mocha.accent
                    font.bold: true
                    font.pixelSize: Kirigami.Units.gridUnit * 1.1
                }
                PlasmaComponents3.Label {
                    text: Qt.formatDate(full.hub.today, "MMMM d, yyyy")
                    color: Mocha.subtext0
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            TabSwitcher {
                id: tabs
                tabs: [
                    { text: "Calendar", icon: "view-calendar-symbolic" },
                    { text: "System", icon: "speedometer-symbolic" }
                ]
                // Restore last tab once; afterwards tabs.currentIndex is the source of truth.
                Component.onCompleted: {
                    const saved = Plasmoid.configuration.lastTab;
                    currentIndex = (saved >= 0 && saved < count) ? saved : 0;
                }
                onCurrentIndexChanged: Plasmoid.configuration.lastTab = currentIndex
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: tabs.currentIndex

            CalendarTab {
                hub: full.hub
            }
            StatsTab {
                active: full.hub.expanded && tabs.currentIndex === 1
            }
        }
    }
}
