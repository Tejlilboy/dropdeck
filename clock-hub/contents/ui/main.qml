import QtQuick
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    property date now: new Date()
    // Only changes when the calendar day changes, so the month view isn't rebuilt every second.
    property date today: new Date()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            root.now = new Date();
            if (root.now.toDateString() !== root.today.toDateString()) {
                root.today = root.now;
            }
        }
    }

    preferredRepresentation: compactRepresentation
    compactRepresentation: CompactView { hub: root }
    fullRepresentation: FullView { hub: root }

    toolTipMainText: Qt.formatDate(now, "dddd, MMMM d, yyyy")
    toolTipSubText: Qt.formatTime(now, Qt.locale().timeFormat(Locale.LongFormat))
}
