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
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            clockHub.now = new Date();
            if (clockHub.now.toDateString() !== clockHub.today.toDateString()) {
                clockHub.today = clockHub.now;
            }
        }
    }

    Settings {
        id: settings
        category: "ClockSheet"
        property int lastTab: 0
    }

    function open(tab) {
        if (tab >= 0 && tab < tabs.count) tabs.currentIndex = tab;
        clockHub.now = new Date();
        show();
        raise();
        requestActivate();
        sheet.forceActiveFocus();
        reveal.restart();
    }
    function close() {
        wasActive = false;
        hide();
    }
    function cycle(step) {
        tabs.currentIndex = (tabs.currentIndex + step + tabs.count) % tabs.count;
    }

    Connections {
        target: win.bridge
        function onToggleRequested() { win.visible ? win.close() : win.open(-1); }
        function onOpenRequested(tab) { win.open(tab); }
        function onCloseRequested() { win.close(); }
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
        transform: Translate { id: slide; y: 0 }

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
                        text: Qt.formatTime(clockHub.now, Qt.locale().timeFormat(Locale.ShortFormat))
                        color: Mocha.text
                        font.pixelSize: 28
                        font.bold: true
                    }
                    Text {
                        Layout.preferredHeight: 15
                        verticalAlignment: Text.AlignVCenter
                        text: Qt.formatDate(clockHub.today, "dddd, MMMM d")
                        color: Mocha.mauve
                        font.pixelSize: 13
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }

                TabSwitcher {
                    id: tabs
                    tabs: [
                        { text: "Calendar", icon: "calendar" },
                        { text: "System", icon: "gauge" },
                        { text: "GitHub", icon: "git-branch" }
                    ]
                    Component.onCompleted: {
                        const saved = settings.lastTab;
                        currentIndex = (saved >= 0 && saved < count) ? saved : 0;
                    }
                    onCurrentIndexChanged: settings.lastTab = currentIndex
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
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
                    active: win.visible && tabs.currentIndex === 2
                    cardRadius: win.cardRadius
                }
            }
        }
    }
}
