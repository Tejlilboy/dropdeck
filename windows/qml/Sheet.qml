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

    // Every page. Which are on, and their order (the order they were switched on in Settings),
    // comes from appSettings.shownPages (switched-on order; tabs can be dragged in customize
    // mode); tabs, keys 1-6 and --open follow that order.
    readonly property var allPages: [
        { key: "dashboard", text: "Dashboard", icon: "layout-dashboard", width: 720 },
        { key: "media", text: "Media", icon: "music", width: 540, height: bridge.lyrics.allowed ? 470 : defaultHeight },
        { key: "calendar", text: "Calendar", icon: "calendar", width: 610 },
        { key: "system", text: "System", icon: "gauge", width: 590 },
        { key: "notes", text: "Notes", icon: "sticky-note", width: 560 },
        { key: "github", text: "GitHub", icon: "git-branch", width: 650 }
    ]
    readonly property var pages: appSettings.shownPages.map(k => allPages.find(p => p.key === k)).filter(p => !!p)
    // Stay on the same page when another one is switched on or off.
    property string lastKey: ""
    onPagesChanged: {
        const i = indexOf(lastKey);
        if (i >= 0 && i !== tabs.currentIndex) tabs.currentIndex = i;
    }
    onPageChanged: lastKey = page
    readonly property string page: pages[Math.min(tabs.currentIndex, pages.length - 1)].key
    function indexOf(key) { return pages.findIndex(p => p.key === key); }

    // ---- Size ----
    // Every page has a default width; in customize mode the user drags the edges and each page
    // keeps its own size. The settings panel needs at least settingsWidth x defaultHeight.
    readonly property int defaultHeight: 405
    readonly property int settingsWidth: 640
    readonly property int minBodyWidth: 480
    readonly property int minBodyHeight: 320
    readonly property int limitWidth: Math.max(720, Math.min(bridge.screenRect.width - flare * 2 - 40, 1600))
    readonly property int limitHeight: Math.max(defaultHeight, Math.min(bridge.screenRect.height - 40, 1000))

    property alias customize: settings.customize
    readonly property var sizes: { try { return JSON.parse(settings.pageSizes) || {}; } catch (e) { return {}; } }
    readonly property bool hasCustomSizes: Object.keys(sizes).length > 0
    function resetSizes() { settings.pageSizes = "{}"; }
    function clamp(v, lo, hi) { return Math.round(Math.max(lo, Math.min(hi, v))); }
    function sizeOf(p) {
        const s = sizes[p.key];
        return { w: clamp(s ? s.w : p.width, minBodyWidth, limitWidth),
                 h: clamp(s ? s.h : (p.height || defaultHeight), minBodyHeight, limitHeight) };
    }
    property var liveSize: null // while an edge is being dragged
    property bool resizing: false
    readonly property var pageSize: liveSize || sizeOf(pages[Math.min(tabs.currentIndex, pages.length - 1)])
    function commitSize() {
        if (liveSize) {
            const s = Object.assign({}, sizes);
            s[page] = { w: clamp(liveSize.w, minBodyWidth, limitWidth), h: clamp(liveSize.h, minBodyHeight, limitHeight) };
            settings.pageSizes = JSON.stringify(s);
        }
        liveSize = null;
        resizing = false;
    }

    readonly property int targetWidth: Math.max(pageSize.w, settingsPanel.visible ? settingsWidth : 0)
    readonly property int targetHeight: Math.max(pageSize.h, settingsPanel.visible ? defaultHeight : 0)
    property bool animateWidth: false
    property real bodyWidth: targetWidth
    property real bodyHeight: targetHeight
    Behavior on bodyWidth { enabled: win.animateWidth && !win.resizing; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on bodyHeight { enabled: win.animateWidth && !win.resizing; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

    // The native window is resized only when the largest page changes (or customize mode toggles);
    // in customize mode it is as large as a page may get, so dragging never resizes it.
    readonly property int windowBodyWidth: customize ? limitWidth
        : Math.max(settingsWidth, ...pages.map(p => sizeOf(p).w))
    readonly property int windowBodyHeight: customize ? limitHeight
        : Math.max(defaultHeight, ...pages.map(p => sizeOf(p).h))

    readonly property int flare: 28
    readonly property int pad: 16
    readonly property int cardRadius: Math.round(Units.gridUnit * 0.75)
    readonly property int bottomRadius: cardRadius + pad // concentric with the cards
    property bool wasActive: false

    width: windowBodyWidth + flare * 2
    height: windowBodyHeight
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
        property bool customize: false
        property string pageSizes: "{}" // {"media": {"w": 560, "h": 420}, ...}
    }

    signal closed()

    // Only the deck itself takes clicks; the transparent rest of the window passes them to the apps
    // below. While the size glides, the region covers both the old and the new size.
    function updateMask() {
        const w = Math.ceil(Math.max(bodyWidth, targetWidth)) + flare * 2;
        const h = Math.ceil(Math.max(bodyHeight, targetHeight)) + 6; // + the bottom resize grip
        bridge.setInputRegion(win, Math.floor((width - w) / 2), 0, w, h);
    }
    onTargetWidthChanged: Qt.callLater(updateMask)
    onTargetHeightChanged: Qt.callLater(updateMask)
    onBodyWidthChanged: if (Math.abs(bodyWidth - targetWidth) < 0.5) Qt.callLater(updateMask)
    onBodyHeightChanged: if (Math.abs(bodyHeight - targetHeight) < 0.5) Qt.callLater(updateMask)
    onWidthChanged: Qt.callLater(updateMask)
    onHeightChanged: Qt.callLater(updateMask)

    function open(tab) {
        animateWidth = false; // open at the page's width, no glide
        updateMask();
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
        weatherBadge.close();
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
            else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && event.key - Qt.Key_1 < tabs.count) tabs.currentIndex = event.key - Qt.Key_1;
            else return;
            event.accepted = true;
        }

        ParallelAnimation {
            id: reveal
            NumberAnimation { target: slide; property: "y"; from: -win.height; to: 0; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: sheet; property: "opacity"; from: 0.4; to: 1; duration: 200 }
        }

        // Transparent margins beside a narrower page: a click there counts as a click outside.
        // (The input region normally sends those clicks to the apps below anyway.)
        MouseArea {
            anchors.fill: parent
            onPressed: win.close()
        }

        Item {
            id: body
            x: Math.round((win.width - win.bodyWidth) / 2) - win.flare
            width: win.bodyWidth + win.flare * 2
            height: win.bodyHeight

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
                    z: 2 // the weather popup opens over the page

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

                    Item { // weather sits here, centred in the gap, when there's room
                        id: weatherSlot
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        WeatherBadge {
                            id: weatherBadge
                            x: Math.round(Math.max(4, (weatherSlot.width - width) / 2))
                            weather: win.bridge.weather
                            room: weatherSlot.width
                        }
                    }

                    TabSwitcher {
                        id: tabs
                        tabs: win.pages
                        reorderable: win.customize && !settingsPanel.visible
                        onMoved: (from, to) => appSettings.movePage(win.pages[from].key, to)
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
                        currentIndex: win.allPages.findIndex(p => p.key === win.page)

                        DashboardTab {
                            bridge: win.bridge
                            active: win.visible && win.page === "dashboard"
                            cardRadius: win.cardRadius
                            onOpenPage: key => win.openPage(key)
                        }
                        MediaTab {
                            id: mediaTab
                            media: win.bridge.media
                            lyrics: win.bridge.lyrics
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
                        NotesTab {
                            notes: win.bridge.notes
                            cardRadius: win.cardRadius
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
                        deck: win
                        onVisibleChanged: if (!visible) sheet.forceActiveFocus()
                    }
                }
            }

            // ---- Customize mode: drag the left, right or bottom edge, or a bottom corner ----
            Item {
                id: handles
                anchors.fill: parent
                visible: win.customize && !settingsPanel.visible
                readonly property bool active: left.containsMouse || right.containsMouse || bottom.containsMouse
                                               || bottomLeft.containsMouse || bottomRight.containsMouse || win.resizing
                readonly property int grip: 6
                readonly property int r: win.bottomRadius

                // Side edges move together (the deck is centred), so both light up.
                readonly property bool sides: left.containsMouse || right.containsMouse || bottomLeft.containsMouse || bottomRight.containsMouse
                readonly property bool base: bottom.containsMouse || bottomLeft.containsMouse || bottomRight.containsMouse
                EdgeLine { x: win.flare - 1.5; y: win.flare; width: 3; height: win.bodyHeight - win.flare - handles.r; lit: handles.sides }
                EdgeLine { x: win.flare + win.bodyWidth - 1.5; y: win.flare; width: 3; height: win.bodyHeight - win.flare - handles.r; lit: handles.sides }
                EdgeLine { x: win.flare + handles.r; y: win.bodyHeight - 1.5; width: win.bodyWidth - handles.r * 2; height: 3; lit: handles.base }

                ResizeHandle { id: left; edge: 1; x: win.flare - handles.grip; y: win.flare; width: handles.grip * 2; height: win.bodyHeight - win.flare - handles.r }
                ResizeHandle { id: right; edge: 2; x: win.flare + win.bodyWidth - handles.grip; y: win.flare; width: handles.grip * 2; height: win.bodyHeight - win.flare - handles.r }
                ResizeHandle { id: bottom; edge: 4; x: win.flare + handles.r; y: win.bodyHeight - handles.grip; width: win.bodyWidth - handles.r * 2; height: handles.grip * 2 }
                ResizeHandle { id: bottomLeft; edge: 5; x: win.flare - handles.grip; y: win.bodyHeight - handles.r; width: handles.r + handles.grip; height: handles.r + handles.grip }
                ResizeHandle { id: bottomRight; edge: 6; x: win.flare + win.bodyWidth - handles.r; y: win.bodyHeight - handles.r; width: handles.r + handles.grip; height: handles.r + handles.grip }

                Rectangle { // size readout
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: win.bodyHeight - height - 10
                    visible: handles.active
                    width: sizeText.implicitWidth + 20
                    height: 24
                    radius: 12
                    color: theme.crust
                    border.color: theme.surface1
                    Text {
                        id: sizeText
                        anchors.centerIn: parent
                        text: Math.round(win.bodyWidth) + " × " + Math.round(win.bodyHeight)
                        color: theme.subtext0
                        font.pixelSize: 12
                        font.bold: true
                    }
                }
            }
        }
    }

    // A faint line marks each draggable edge in customize mode; it lights up under the mouse.
    component EdgeLine: Rectangle {
        property bool lit: false
        radius: 1.5
        color: lit ? theme.text : theme.subtext0
        opacity: lit ? 0.9 : 0.5
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    // edge: 1 left, 2 right, 4 bottom (5 and 6 are the bottom corners). The deck is centred, so
    // a side edge moves both sides and the edge stays under the cursor.
    component ResizeHandle: MouseArea {
        property int edge
        property real sx
        property real sy
        property var start
        hoverEnabled: true
        preventStealing: true
        cursorShape: edge === 4 ? Qt.SizeVerCursor : edge === 5 ? Qt.SizeBDiagCursor
                   : edge === 6 ? Qt.SizeFDiagCursor : Qt.SizeHorCursor
        onPressed: mouse => {
            const p = mapToItem(sheet, mouse.x, mouse.y);
            sx = p.x; sy = p.y;
            start = { w: win.pageSize.w, h: win.pageSize.h };
            win.resizing = true;
            win.liveSize = start;
        }
        onPositionChanged: mouse => {
            if (!pressed || !start) return;
            const p = mapToItem(sheet, mouse.x, mouse.y);
            let w = start.w, h = start.h;
            if (edge & 1) w = start.w - 2 * (p.x - sx);
            if (edge & 2) w = start.w + 2 * (p.x - sx);
            if (edge & 4) h = start.h + (p.y - sy);
            win.liveSize = { w: win.clamp(w, win.minBodyWidth, win.limitWidth),
                             h: win.clamp(h, win.minBodyHeight, win.limitHeight) };
        }
        onReleased: win.commitSize()
        onCanceled: win.commitSize()
    }
}
