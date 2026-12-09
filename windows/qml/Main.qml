import QtQuick
import QtQml.Models

// Root: the desktop pill lives all the time; the sheet is created on demand and destroyed
// 30 s after it closes, so an idle app holds only the tiny pill window.
QtObject {
    id: root

    required property QtObject bridge
    property var sheet: null
    property int pendingTab: -1

    function openSheet(tab) {
        unload.stop();
        if (sheet) {
            sheet.open(tab);
        } else {
            pendingTab = tab;
            sheets.active = true; // onObjectAdded opens it
        }
    }
    function toggleSheet() {
        if (sheet && sheet.visible) sheet.close();
        else openSheet(-1);
    }

    property Pill pill: Pill {
        bridge: root.bridge
        onClicked: root.toggleSheet()
    }

    property Instantiator sheets: Instantiator {
        active: false
        model: 1
        delegate: Sheet {
            bridge: root.bridge
            onClosed: unload.restart()
        }
        onObjectAdded: (index, object) => {
            root.sheet = object;
            object.open(root.pendingTab);
        }
        onObjectRemoved: root.sheet = null
    }

    property Timer unload: Timer {
        interval: 30000
        onTriggered: root.sheets.active = false
    }

    property Connections commands: Connections {
        target: root.bridge
        function onToggleRequested() { root.toggleSheet(); }
        function onOpenRequested(tab) { root.openSheet(tab); }
        function onCloseRequested() { if (root.sheet) root.sheet.close(); }
    }
}
