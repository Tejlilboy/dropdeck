import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtCore
import "mocha.js" as Mocha
import "units.js" as Units

// Dropdeck grounded on the TOP edge of the primary screen, horizontally centered.
// Win+Alt+C or the desktop pill toggles it; Esc or clicking elsewhere closes it.
// Each page has its own width; the body glides between them. The window itself stays at the
// widest size (resizing a native window every frame would stutter); the unused margins are
// transparent and close the deck when clicked, like any other click outside it.
Window {
    id: win

    required property QtObject bridge

    // Pages in order. GitHub is last, so hiding it leaves the other indices alone.
    readonly property var allPages: [
        { key: "dashboard", text: "Dashboard", icon: "layout-dashboard", width: 720 },
        { key: "media", text: "Media", icon: "music", width: 540 },
        { key: "calendar", text: "Calendar", icon: "calendar", width: 610 },
        { key: "system", text: "System", icon: "gauge", width: 590 },
        { key: "github", text: "GitHub", icon: "git-branch", width: 650 }
    ]
    readonly property var pages: appSettings.showGitHub ? allPages : allPages.slice(0, 4)
    readonly property string page: pages[Math.min(tabs.currentIndex, pages.length - 1)].key
    function indexOf(key) { return pages.findIndex(p => p.key === key); }

    readonly property int maxBodyWidth: 720
    readonly property int settingsWidth: 640 // the settings panel needs room for two columns
    readonly property int targetWidth: Math.max(pages[Math.min(tabs.currentIndex, pages.length - 1)].width,
                                                settingsPanel.visible ? settingsWidth : 0)
    property bool animateWidth: false
    property real bodyWidth: targetWidth
    Behavior on bodyWidth { enabled: win.animateWidth; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

    readonly property int bodyHeight: 405
    readonly property int flare: 28
    readonly property int pad: 16
    readonly property int cardRadius: Math.round(Units.gridUnit * 0.75)
    readonly property int bottomRadius: cardRadius + pad // concentric with the cards
    property bool wasActive: false

    width: maxBodyWidth + flare * 2
    height: bodyHeight
    x: bridge.screenRect.x + Math.round((bridge.screenRect.width - width) / 2)
    y: bridge.screenRect.y
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"
    visible: false
    title: "Dropdeck"
    onVisibleChanged: bridge.sheetOpen = visible

    // Sampling runs only while a page that shows it is on screen.
    readonly property bool statsActive: visible && !hiding && (page === "dashboard" || page === "system")
    readonly property bool mediaActive: visible && !hiding && (page === "dashboard" || page === "media")
    onStatsActiveChanged: bridge.stats.setActive(statsActive)
    onMediaActiveChanged: bridge.media.setActive(mediaActive)
    Component.onDestruction: { bridge.stats.setActive(false); bridge.media.setActive(false); }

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
        category: "Deck"
        property int lastPage: 0
    }

    signal closed()

    function open(tab) {
        animateWidth = false; // open at the page's width, no glide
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
        Qt.callLater(() => win.animateWidth = true);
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
    function openPage(key) {
        const i = indexOf(key);
        if (i >= 0) tabs.currentIndex = i;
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
            else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_5 && event.key - Qt.Key_1 < tabs.count) tabs.currentIndex = event.key - Qt.Key_1;
            else return;
            event.accepted = true;
        }

        ParallelAnimation {
            id: reveal
            NumberAnimation { target: slide; property: "y"; from: -win.height; to: 0; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: sheet; property: "opacity"; from: 0.4; to: 1; duration: 200 }
        }

        // Transparent margins beside a narrower page: a click there counts as a click outside.
        MouseArea {
            anchors.fill: parent
            onPressed: win.close()
        }

        Item {
            id: body
            x: Math.round((win.width - win.bodyWidth) / 2) - win.flare
            width: win.bodyWidth + win.flare * 2
            height: win.height

            MouseArea { // clicks on the deck's own background stay in the deck
                x: win.flare
                width: win.bodyWidth
                height: parent.height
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
                        tabs: win.pages
                        Component.onCompleted: {
                            const saved = settings.lastPage;
                            currentIndex = (saved >= 0 && saved < count) ? saved : 0;
                        }
                        onCountChanged: if (currentIndex >= count) currentIndex = 0
                        onCurrentIndexChanged: settings.lastPage = currentIndex
                    }

                    NavButton {
                        iconName: settingsPanel.visible ? "x" : "settings"
                        onClicked: settingsPanel.visible ? settingsPanel.close() : settingsPanel.open()
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true // while the width glides, nothing pokes out of the body

                    StackLayout {
                        anchors.fill: parent
                        currentIndex: tabs.currentIndex

                        DashboardTab {
                            bridge: win.bridge
                            active: win.visible && win.page === "dashboard"
                            cardRadius: win.cardRadius
                            onOpenPage: key => win.openPage(key)
                        }
                        MediaTab {
                            media: win.bridge.media
                            cardRadius: win.cardRadius
                        }
                        CalendarTab {
                            hub: clockHub
                            calendar: win.bridge.calendar
                            sideEvents: true
                        }
                        StatsTab {
                            source: win.bridge.stats
                        }
                        GitHubTab {
                            github: win.bridge.github
                            active: win.visible && win.page === "github"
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
}
