import QtQuick
import QtQml.Models

// Root: the desktop pill lives all the time; the sheet is created on demand and destroyed
// 30 s after it closes, so an idle app holds only the tiny pill window.
QtObject {
    id: root

    required property QtObject bridge
    property var sheet: null
    property int pendingTab: -1

    property bool pendingActivate: true
    // With Auto hide off, a fullscreen app pushes the deck away and it comes back afterwards.
    property bool restoreAfterFullscreen: false

    function openSheet(tab, activate) {
        unload.stop();
        if (sheet) {
            sheet.open(tab, activate);
        } else {
            pendingTab = tab;
            pendingActivate = activate !== false;
            sheets.active = true; // onObjectAdded opens it
        }
    }
    function toggleSheet() {
        restoreAfterFullscreen = false;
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
            object.open(root.pendingTab, root.pendingActivate);
            root.pendingActivate = true;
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
        function onCloseRequested() { root.restoreAfterFullscreen = false; if (root.sheet) root.sheet.close(); }
        function onFullscreenChanged() {
            if (appSettings.autoHide) {
                root.restoreAfterFullscreen = false;
            } else if (root.bridge.fullscreenActive) {
                if (root.sheet && root.sheet.visible) {
                    root.restoreAfterFullscreen = true;
                    root.sheet.close();
                }
            } else if (root.restoreAfterFullscreen) {
                root.restoreAfterFullscreen = false;
                root.openSheet(-1, false);
            }
        }
    }
}
