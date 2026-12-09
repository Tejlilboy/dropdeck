import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtCore
import "mocha.js" as Mocha
import "units.js" as Units

// Clock sheet grounded on the TOP edge of the primary screen, horizontally centered.
// Win+Alt+C or the desktop pill toggles it; Esc or clicking elsewhere closes it.
Window {
    id: win

    required property QtObject bridge

    readonly property int bodyWidth: 610
    readonly property int bodyHeight: 405
    readonly property int flare: 28
    readonly property int pad: 16
    readonly property int cardRadius: Math.round(Units.gridUnit * 0.75)
    readonly property int bottomRadius: cardRadius + pad // concentric with the cards
    property bool wasActive: false

    width: bodyWidth + flare * 2
    height: bodyHeight
    x: bridge.screenRect.x + Math.round((bridge.screenRect.width - width) / 2)
    y: bridge.screenRect.y
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"
    visible: false
    title: "Clock sheet"
    onVisibleChanged: bridge.sheetOpen = visible

    QtObject {
        id: clockHub
        property date now: new Date()
        property date today: new Date()
        property bool expanded: win.visible
    }
    // Ticks once a minute, on the minute (no seconds shown).
    Timer {
        id: minuteTimer
        onTriggered: win.tick()
    }
    function tick() {
        clockHub.now = new Date();
        if (clockHub.now.toDateString() !== clockHub.today.toDateString()) {
            clockHub.today = clockHub.now;
        }
        minuteTimer.interval = 60050 - Date.now() % 60000;
        if (visible) minuteTimer.restart();
    }

    Settings {
        id: settings
        category: "ClockSheet"
        property int lastTab: 0
    }

    signal closed()

    function open(tab) {
        if (tab >= 0 && tab < tabs.count) tabs.currentIndex = tab;
        // Start above the edge before the window maps, or its first frame shows the resting position.
        reveal.stop();
        hiding = false;
        slide.y = -win.height;
        sheet.opacity = 0.4;
        settingsPanel.close();
        sheet.visible = true;
        show();
        tick();
        raise();
        requestActivate();
        sheet.forceActiveFocus();
        reveal.restart();
    }
    // Windows re-shows a window with its last frame, so draw an empty one before hiding;
    // otherwise the next open flashes the old, fully open sheet.
    property bool hiding: false
    function close() {
        if (!visible || hiding) return;
        wasActive = false;
        minuteTimer.stop();
        hiding = true;
        settingsPanel.close();
        sheet.visible = false;
        hideLater.restart(); // a few frames, so the empty one is on screen before the window hides
    }
    Timer {
        id: hideLater
        interval: 60
        onTriggered: {
            if (!win.hiding) return;
            win.hiding = false;
            win.hide();
            win.closed();
        }
    }
    function cycle(step) {
        tabs.currentIndex = (tabs.currentIndex + step + tabs.count) % tabs.count;
    }

    onActiveChanged: {
        if (active) {
            wasActive = true;
        } else if (wasActive && visible) {
            close();
        }
    }

    Item {
        id: sheet
        width: win.width
        height: win.height
        focus: true
        transform: Translate { id: slide; y: -win.height }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) win.close();
            else if (event.key === Qt.Key_Right || (event.key === Qt.Key_Tab && event.modifiers & Qt.ControlModifier)) win.cycle(1);
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) win.cycle(-1);
            else return;
            event.accepted = true;
        }

        ParallelAnimation {
            id: reveal
            NumberAnimation { target: slide; property: "y"; from: -win.height; to: 0; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: sheet; property: "opacity"; from: 0.4; to: 1; duration: 200 }
        }

        GroundedShape {
            anchors.fill: parent
            flare: win.flare
            radius: win.bottomRadius
        }

        ColumnLayout {
            x: win.flare + win.pad
            y: win.pad
            width: win.bodyWidth - win.pad * 2
            height: win.bodyHeight - win.pad * 2
            spacing: Units.largeSpacing

            RowLayout {
                Layout.fillWidth: true
                spacing: Units.largeSpacing

                // Fixed line heights: Segoe's line box is taller than Inter's and would squeeze the tabs.
                ColumnLayout {
                    spacing: 0
                    Text {
                        Layout.preferredHeight: 33
                        verticalAlignment: Text.AlignVCenter
                        text: Qt.formatTime(clockHub.now, (appSettings.use24h ? "HH:mm" : "h:mm AP"))
                        color: theme.text
                        font.pixelSize: 28
                        font.bold: true
                    }
                    Text {
                        Layout.preferredHeight: 15
                        verticalAlignment: Text.AlignVCenter
                        text: Qt.formatDate(clockHub.today, "dddd, MMMM d")
                        color: theme.subtext0
                        font.pixelSize: 13
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }

                TabSwitcher {
                    id: tabs
                    // GitHub is last, so hiding it leaves the other indices alone.
                    tabs: [
                        { text: "Calendar", icon: "calendar" },
                        { text: "System", icon: "gauge" }
                    ].concat(appSettings.showGitHub ? [{ text: "GitHub", icon: "git-branch" }] : [])
                    Component.onCompleted: {
                        const saved = settings.lastTab;
                        currentIndex = (saved >= 0 && saved < count) ? saved : 0;
                    }
                    onCountChanged: if (currentIndex >= count) currentIndex = 0
                    onCurrentIndexChanged: settings.lastTab = currentIndex
                }

                NavButton {
                    iconName: settingsPanel.visible ? "x" : "settings"
                    onClicked: settingsPanel.visible ? settingsPanel.close() : settingsPanel.open()
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                StackLayout {
                    anchors.fill: parent
                    currentIndex: tabs.currentIndex

                    CalendarTab {
                        hub: clockHub
                        calendar: win.bridge.calendar
                        sideEvents: true
                    }
                    StatsTab {
                        source: win.bridge.stats
                        active: win.visible && tabs.currentIndex === 1
                    }
                    GitHubTab {
                        github: win.bridge.github
                        active: win.visible && appSettings.showGitHub && tabs.currentIndex === 2
                        cardRadius: win.cardRadius
                    }
                }

                SettingsPanel {
                    id: settingsPanel
                    objectName: "settingsPanel"
                    anchors.fill: parent
                    bridge: win.bridge
                    onVisibleChanged: if (!visible) sheet.forceActiveFocus()
                }
            }
        }
    }
}
