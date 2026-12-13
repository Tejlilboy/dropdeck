import QtQuick
import QtQuick.Layouts
import "mocha.js" as Mocha
import "units.js" as Units

// Dashboard: one card per page, a quick synopsis of each. Click a card to open its page.
// It never starts anything expensive: GitHub shows what the GitHub page last fetched (no gh,
// no WSL), stats and media only sample while the deck is open on a page that shows them.
Item {
    id: dash

    required property QtObject bridge
    property bool active: false
    property int cardRadius: Math.round(Units.gridUnit * 0.75)
    signal openPage(string key)

    readonly property var stats: bridge.stats.data
    readonly property var m: bridge.media.state
    // One card per page that's switched on; an odd one out spans the full width.
    function shown(key) { return !appSettings.hiddenPages.includes(key); }
    readonly property var cardKeys: ["media", "calendar", "system", "github"].filter(k => shown(k))
    function span(key) { return cardKeys.length % 2 === 1 && cardKeys[cardKeys.length - 1] === key ? 2 : 1; }

    function num(v) { return typeof v === "number" && !isNaN(v) ? v : 0; }
    function pad2(n) { return n < 10 ? "0" + n : "" + n; }
    function iso(d) { return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()); }
    function showTime(hhmm) {
        const p = hhmm.split(":");
        return Qt.formatTime(new Date(2000, 0, 1, Number(p[0]), Number(p[1])), appSettings.use24h ? "HH:mm" : "h:mm AP");
    }
    function ago(ms) {
        const s = Math.max(0, ms / 1000);
        if (s < 60) return "just now";
        if (s < 3600) return Math.floor(s / 60) + "m ago";
        if (s < 86400) return Math.floor(s / 3600) + "h ago";
        return Math.floor(s / 86400) + "d ago";
    }

    // ── Calendar: today's items, or the next upcoming one ─────────────────────
    property var today: []
    property var upcoming: null
    function loadCalendar() {
        const now = new Date();
        const byYear = {};
        const events = y => byYear[y] || (byYear[y] = bridge.calendar.events(y));
        const open = list => (list || []).filter(e => !e.done); // ticked-off school items drop out
        today = open(events(now.getFullYear())[iso(now)]);
        upcoming = null;
        if (today.length) return;
        for (let i = 1; i <= 60 && !upcoming; i++) {
            const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + i);
            const list = open(events(d.getFullYear())[iso(d)]);
            if (list && list.length) upcoming = { date: d, item: list[0] };
        }
    }
    Connections { target: dash.bridge.calendar; function onChanged() { dash.loadCalendar(); } }

    // ── GitHub: cached data only ──────────────────────────────────────────────
    property var repos: []
    property var local: ({})
    property real cacheAge: -1
    function loadGitHub() {
        repos = []; local = ({}); cacheAge = -1;
        if (!bridge.github.allowed) return;
        try {
            const c = bridge.github.cached();
            if (c) repos = JSON.parse(c).data.viewer.repositories.nodes;
            const l = bridge.github.cachedLocal();
            if (l) local = JSON.parse(l);
            cacheAge = bridge.github.cacheAge();
        } catch (e) { repos = []; }
    }
    readonly property var attention: repos.filter(r => local[r.name] && (local[r.name].ahead > 0 || local[r.name].changed > 0))
    Connections {
        target: dash.bridge.github
        function onDataReady() { dash.loadGitHub(); }
        function onLocalReady() { dash.loadGitHub(); }
        function onSetupChanged() { dash.loadGitHub(); }
    }

    // ── Media position ────────────────────────────────────────────────────────
    property double now: Date.now()
    Timer { interval: 1000; repeat: true; running: dash.active && dash.m.playing === true; onTriggered: dash.now = Date.now() }
    readonly property real mediaFraction: {
        const d = m.duration || 0;
        if (d <= 0) return 0;
        let p = m.position || 0;
        if (m.playing && m.updatedAt > 0) p += Math.max(0, now - m.updatedAt) / 1000 * (m.rate || 1);
        return Math.min(1, p / d);
    }

    property date day: new Date()
    onActiveChanged: if (active) { now = Date.now(); day = new Date(); loadCalendar(); loadGitHub(); }
    Component.onCompleted: { loadCalendar(); loadGitHub(); }

    // ── Card shell ────────────────────────────────────────────────────────────
    component Card: Rectangle {
        id: card
        property string title
        property string iconName
        property string page
        default property alias content: body.data
        radius: dash.cardRadius
        color: theme.base
        border.color: hover.containsMouse ? theme.surface1 : theme.surface0
        Behavior on border.color { ColorAnimation { duration: 100 } }
        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: dash.openPage(card.page)
        }
        RowLayout {
            id: head
            x: 12; y: 10
            width: parent.width - 24
            spacing: 6
            Icon { name: card.iconName; color: theme.subtext0; strokeWidth: 2.4; Layout.preferredWidth: 14; Layout.preferredHeight: 14 }
            Text { text: card.title; color: theme.subtext0; font.pixelSize: 12; font.bold: true; Layout.fillWidth: true }
            Icon { name: "chevron-right"; color: hover.containsMouse ? theme.text : theme.overlay0; strokeWidth: 2.4; Layout.preferredWidth: 14; Layout.preferredHeight: 14 }
        }
        Item {
            id: body
            x: 12
            y: head.y + head.height + 8
            width: parent.width - 24
            height: parent.height - y - 10
        }
    }
    component SmallButton: MouseArea {
        id: sb
        property string iconName
        property bool primary: false
        implicitWidth: primary ? 32 : 28
        implicitHeight: implicitWidth
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        opacity: enabled ? 1 : 0.35
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: sb.primary ? theme.text : sb.containsMouse ? theme.surface0 : "transparent"
        }
        Icon {
            anchors.centerIn: parent
            width: parent.width * 0.48; height: width
            name: sb.iconName; strokeWidth: 2.4
            color: sb.primary ? theme.mantle : theme.subtext1
        }
    }

    Text {
        anchors.centerIn: parent
        visible: dash.cardKeys.length === 0
        text: "Every other page is switched off. Turn pages on in Settings → Pages."
        color: theme.subtext0
    }

    GridLayout {
        anchors.fill: parent
        columns: 2
        rowSpacing: Units.largeSpacing
        columnSpacing: Units.largeSpacing
        uniformCellWidths: true
        uniformCellHeights: true

        // Now playing
        Card {
            visible: dash.shown("media")
            Layout.columnSpan: dash.span("media")
            Layout.fillWidth: true; Layout.fillHeight: true
            title: "NOW PLAYING"; iconName: "music"; page: "media"

            Text {
                visible: dash.m.hasSession !== true && dash.m.switching !== true
                anchors.verticalCenter: parent.verticalCenter
                text: "Nothing playing"
                color: theme.overlay0
            }
            RowLayout { // placeholder while a skipped-to song loads (see MediaTab)
                visible: dash.m.hasSession !== true && dash.m.switching === true
                anchors.fill: parent
                spacing: 10
                SequentialAnimation on opacity {
                    running: dash.m.switching === true && dash.active
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.45; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.45; to: 1; duration: 700; easing.type: Easing.InOutSine }
                }
                Rectangle { Layout.preferredWidth: 72; Layout.preferredHeight: 72; Layout.alignment: Qt.AlignVCenter; radius: 8; color: theme.surface0 }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 7
                    Rectangle { Layout.fillWidth: true; Layout.maximumWidth: 160; Layout.preferredHeight: 14; radius: 7; color: theme.surface0 }
                    Rectangle { Layout.fillWidth: true; Layout.maximumWidth: 100; Layout.preferredHeight: 11; radius: 5.5; color: theme.surface0 }
                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 5; radius: 2.5; color: theme.surface0 }
                }
            }
            RowLayout {
                visible: dash.m.hasSession === true
                anchors.fill: parent
                spacing: 10
                CoverImage {
                    Layout.preferredWidth: 72; Layout.preferredHeight: 72
                    Layout.alignment: Qt.AlignVCenter
                    radius: 8
                    source: dash.m.cover || ""
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2
                    Text { Layout.fillWidth: true; text: dash.m.title || "Untitled"; color: theme.text; font.bold: true; elide: Text.ElideRight }
                    Text { Layout.fillWidth: true; text: dash.m.artist || dash.m.source || ""; color: theme.subtext0; font.pixelSize: 12; elide: Text.ElideRight }
                    Bar { Layout.fillWidth: true; implicitHeight: 10; visible: (dash.m.duration || 0) > 0; value: dash.mediaFraction }
                    RowLayout {
                        spacing: 2
                        SmallButton { iconName: "skip-back"; enabled: dash.m.canPrev === true; onClicked: dash.bridge.media.previous() }
                        SmallButton { iconName: dash.m.playing ? "pause" : "play"; primary: true; onClicked: dash.bridge.media.playPause() }
                        SmallButton { iconName: "skip-forward"; enabled: dash.m.canNext === true; onClicked: dash.bridge.media.next() }
                    }
                }
            }
        }

        // Today
        Card {
            visible: dash.shown("calendar")
            Layout.columnSpan: dash.span("calendar")
            Layout.fillWidth: true; Layout.fillHeight: true
            title: "TODAY · " + Qt.formatDate(dash.day, "ddd, MMM d").toUpperCase(); iconName: "calendar"; page: "calendar"

            ColumnLayout {
                id: todayCol
                anchors.fill: parent
                spacing: 5
                // "Due 11:59 PM" needs more room than "6:30 PM"; all rows share one column width
                readonly property int timeWidth: dash.today.slice(0, 3).some(e => e.kind === "school") ? 90 : 66
                Repeater {
                    model: dash.today.slice(0, 3)
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            color: modelData.kind === "holiday" ? theme.accent : modelData.kind === "school" ? theme.school : Mocha.blue
                        }
                        Text {
                            text: modelData.kind === "holiday" ? "Holiday"
                                : modelData.kind === "school" ? (modelData.time ? "Due " + dash.showTime(modelData.time) : "Due")
                                : modelData.allDay ? "All day" : dash.showTime(modelData.start)
                            color: theme.subtext0; font.pixelSize: 12
                            Layout.preferredWidth: todayCol.timeWidth
                        }
                        Text { Layout.fillWidth: true; text: modelData.title; color: theme.text; elide: Text.ElideRight }
                    }
                }
                Text {
                    visible: dash.today.length > 3
                    text: "+" + (dash.today.length - 3) + " more"
                    color: theme.overlay0; font.pixelSize: 12
                }
                Text {
                    visible: dash.today.length === 0
                    text: "Nothing today"
                    color: theme.text
                }
                Text {
                    visible: dash.today.length === 0 && dash.upcoming !== null
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: dash.upcoming ? "Next: " + dash.upcoming.item.title + " · " + Qt.formatDate(dash.upcoming.date, "ddd, MMM d") : ""
                    color: theme.subtext0; font.pixelSize: 12
                }
                Item { Layout.fillHeight: true }
            }
        }

        // System
        Card {
            Layout.fillWidth: true; Layout.fillHeight: true
            visible: dash.shown("system")
            Layout.columnSpan: dash.span("system")
            title: "SYSTEM"; iconName: "gauge"; page: "system"

            GridLayout {
                anchors.fill: parent
                columns: 2
                columnSpacing: 14
                rowSpacing: 8
                uniformCellWidths: true
                StatRow { iconName: "cpu"; label: "CPU"; accent: theme.accent; valueText: Math.round(dash.num(dash.stats.cpu)) + "%"; fraction: dash.num(dash.stats.cpu) / 100 }
                StatRow { iconName: "monitor"; label: "GPU"; accent: Mocha.green; valueText: Math.round(dash.num(dash.stats.gpu)) + "%"; fraction: dash.num(dash.stats.gpu) / 100 }
                StatRow { iconName: "memory"; label: "RAM"; accent: Mocha.blue; valueText: Math.round(dash.num(dash.stats.ram)) + "%"; fraction: dash.num(dash.stats.ram) / 100 }
                StatRow { iconName: "layers"; label: "VRAM"; accent: Mocha.sapphire; valueText: Math.round(dash.num(dash.stats.vramFraction) * 100) + "%"; fraction: dash.num(dash.stats.vramFraction) }
            }
        }

        // GitHub
        Card {
            visible: dash.shown("github")
            Layout.columnSpan: dash.span("github")
            Layout.fillWidth: true; Layout.fillHeight: true
            title: "GITHUB"; iconName: "git-branch"; page: "github"

            ColumnLayout {
                anchors.fill: parent
                spacing: 5
                Text {
                    visible: !dash.bridge.github.allowed || dash.repos.length === 0
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: !dash.bridge.github.allowed ? "Connect GitHub to see your repositories here."
                                                      : "Open the GitHub page once to load your repositories."
                    color: theme.subtext0; font.pixelSize: 12
                }
                Repeater {
                    model: dash.attention.length ? dash.attention.slice(0, 3) : dash.repos.slice(0, 3)
                    delegate: RowLayout {
                        required property var modelData
                        readonly property var st: dash.local[modelData.name]
                        Layout.fillWidth: true
                        spacing: 8
                        Icon { name: modelData.isPrivate ? "lock" : "git-branch"; color: theme.overlay0; strokeWidth: 2.4; Layout.preferredWidth: 12; Layout.preferredHeight: 12 }
                        Text { Layout.fillWidth: true; text: modelData.name; color: theme.text; elide: Text.ElideRight }
                        Text {
                            text: st && st.ahead > 0 ? "↑" + st.ahead + " to push"
                                 : st && st.changed > 0 ? st.changed + " changed"
                                 : dash.ago(Date.now() - new Date(modelData.pushedAt).getTime())
                            color: st && (st.ahead > 0 || st.changed > 0) ? theme.text : theme.overlay0
                            font.pixelSize: 12
                            font.bold: !!(st && (st.ahead > 0 || st.changed > 0))
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                Text {
                    visible: dash.cacheAge >= 0 && dash.repos.length > 0
                    text: (dash.attention.length ? dash.attention.length + " need attention · " : "") + "updated " + dash.ago(dash.cacheAge * 1000)
                    color: theme.overlay0; font.pixelSize: 11
                }
            }
        }
    }
}
