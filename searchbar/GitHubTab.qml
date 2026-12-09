import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../clock-hub/contents/ui"
import "../clock-hub/contents/ui/mocha.js" as Mocha

// GitHub tab of the clock sheet: contribution heatmap + recently pushed repos.
// Data comes from `gh api graphql` (see GitHub class in searchbar.py), cached on disk.
Item {
    id: gh

    required property QtObject github   // bridge.github
    property bool active: false
    property int cardRadius: Math.round(Kirigami.Units.gridUnit * 0.75)

    property var viewer: null
    property string error: ""
    property bool loading: false
    property double fetchedAt: 0
    property double now: Date.now()
    property string hoverText: ""

    readonly property int cell: 12
    readonly property int gap: 3
    readonly property int step: cell + gap
    readonly property int refreshMs: 5 * 60 * 1000

    // ── Derived data ────────────────────────────────────────────────────────
    readonly property var calendar: viewer ? viewer.contributionsCollection.contributionCalendar : null
    readonly property int weeksShown: Math.max(1, Math.floor((heatArea.width + gap) / step))
    readonly property var visibleWeeks: calendar ? calendar.weeks.slice(-weeksShown) : []
    readonly property var cells: {
        const out = [];
        visibleWeeks.forEach((w, wi) => w.contributionDays.forEach(d => out.push({
            x: wi * step, y: d.weekday * step, level: d.contributionLevel, count: d.contributionCount, date: d.date
        })));
        return out;
    }
    readonly property var monthLabels: {
        const out = [];
        let prev = -1;
        visibleWeeks.forEach((w, wi) => {
            const m = new Date(w.contributionDays[0].date + "T12:00:00").getMonth();
            if (m !== prev && wi < visibleWeeks.length - 2) {
                // A month that only got 1-2 columns at the left edge would collide with the next label
                if (out.length && wi * step - out[out.length - 1].x < 3 * step) out.pop();
                out.push({ x: wi * step, text: Qt.locale().standaloneMonthName(m, Locale.ShortFormat) });
            }
            prev = m;
        });
        return out;
    }
    readonly property int streak: {
        if (!calendar) return 0;
        const days = [].concat(...calendar.weeks.map(w => w.contributionDays));
        let i = days.length - 1;
        if (i >= 0 && days[i].contributionCount === 0) i--; // today isn't over yet
        let n = 0;
        for (; i >= 0 && days[i].contributionCount > 0; i--) n++;
        return n;
    }
    readonly property var repos: viewer ? viewer.repositories.nodes : []

    // ── Helpers ─────────────────────────────────────────────────────────────
    function levelColor(level) {
        const a = { NONE: 0, FIRST_QUARTILE: 0.3, SECOND_QUARTILE: 0.55, THIRD_QUARTILE: 0.8, FOURTH_QUARTILE: 1 }[level] || 0;
        return a === 0 ? Mocha.surface0 : Qt.tint(Mocha.base, Qt.rgba(0.651, 0.890, 0.631, a)); // Mocha green
    }
    function ago(iso) {
        const s = Math.max(0, (now - new Date(iso).getTime()) / 1000);
        if (s < 60) return "just now";
        if (s < 3600) return Math.floor(s / 60) + "m ago";
        if (s < 86400) return Math.floor(s / 3600) + "h ago";
        if (s < 86400 * 30) return Math.floor(s / 86400) + "d ago";
        return Qt.formatDate(new Date(iso), "MMM d");
    }
    function apply(json) {
        try {
            const parsed = JSON.parse(json);
            if (parsed.errors) throw new Error(parsed.errors[0].message);
            viewer = parsed.data.viewer;
            error = "";
        } catch (e) {
            error = "Unexpected reply from GitHub: " + e.message;
        }
    }
    function refresh() {
        loading = true;
        github.refresh();
    }

    Component.onCompleted: {
        const cached = github.cached();
        if (cached) apply(cached);
    }
    onActiveChanged: {
        now = Date.now();
        if (active && now - fetchedAt > refreshMs) refresh();
    }

    Connections {
        target: gh.github
        function onDataReady(json) { gh.apply(json); gh.fetchedAt = Date.now(); gh.loading = false; }
        function onFailed(msg) { gh.error = msg; gh.loading = false; }
    }
    Timer { interval: 30000; running: gh.active; repeat: true; onTriggered: gh.now = Date.now() }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        // ── Contributions card ──────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: contribCol.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: gh.cardRadius
            color: Mocha.base
            border.color: Mocha.surface0

            ColumnLayout {
                id: contribCol
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: gh.viewer ? "@" + gh.viewer.login : "GitHub"
                        color: Mocha.mauve
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pixelSize: 13
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideLeft
                        text: gh.loading ? "Updating…"
                            : gh.error ? gh.error
                            : gh.fetchedAt > 0 ? "Updated " + gh.ago(new Date(gh.fetchedAt).toISOString())
                            : gh.viewer ? "Cached" : ""
                        color: gh.error && !gh.loading ? Mocha.red : Mocha.overlay0
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pixelSize: 11
                    }
                    NavButton {
                        iconName: "view-refresh-symbolic"
                        implicitHeight: Kirigami.Units.gridUnit * 1.4
                        onClicked: gh.refresh()
                    }
                }

                // Month labels + heatmap
                Item {
                    id: heatArea
                    Layout.fillWidth: true
                    implicitHeight: 14 + gh.step * 7 - gh.gap

                    Repeater {
                        model: gh.monthLabels
                        delegate: Text {
                            required property var modelData
                            x: heatGrid.x + modelData.x
                            text: modelData.text
                            color: Mocha.overlay0
                            font.family: Kirigami.Theme.defaultFont.family
                            font.pixelSize: 10
                        }
                    }

                    Item {
                        id: heatGrid
                        y: 14
                        // Right-align so the newest week sits at the right edge
                        x: Math.max(0, heatArea.width - (gh.visibleWeeks.length * gh.step - gh.gap))
                        width: gh.visibleWeeks.length * gh.step
                        height: gh.step * 7

                        Repeater {
                            model: gh.cells
                            delegate: Rectangle {
                                required property var modelData
                                x: modelData.x
                                y: modelData.y
                                width: gh.cell
                                height: gh.cell
                                radius: 3
                                color: gh.levelColor(modelData.level)
                                border.width: cellMouse.containsMouse ? 1 : 0
                                border.color: Mocha.text
                                MouseArea {
                                    id: cellMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onContainsMouseChanged: gh.hoverText = containsMouse
                                        ? (parent.modelData.count === 1 ? "1 contribution" : parent.modelData.count + " contributions")
                                          + " on " + Qt.formatDate(new Date(parent.modelData.date + "T12:00:00"), "MMM d")
                                        : ""
                                }
                            }
                        }
                    }
                }

                Text {
                    text: gh.hoverText
                        || (gh.calendar ? gh.calendar.totalContributions + " contributions in the last year"
                                          + (gh.streak > 0 ? "  ·  🔥 " + gh.streak + "-day streak" : "")
                                        : (gh.loading ? "Loading…" : ""))
                    color: gh.hoverText ? Mocha.text : Mocha.subtext0
                    font.family: Kirigami.Theme.defaultFont.family
                    font.pixelSize: 12
                }
            }
        }

        // ── Recent repos card ───────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: gh.cardRadius
            color: Mocha.base
            border.color: Mocha.surface0
            clip: true

            ListView {
                id: repoList
                anchors.fill: parent
                anchors.margins: 4
                model: gh.repos
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                delegate: MouseArea {
                    id: repoRow
                    required property var modelData
                    width: ListView.view.width
                    height: 30
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.openUrlExternally(modelData.url)

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: repoRow.containsMouse ? Mocha.surface0 : "transparent"
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Kirigami.Icon {
                            source: repoRow.modelData.isPrivate ? "object-locked-symbolic" : "vcs-branch-symbolic"
                            isMask: true
                            color: repoRow.modelData.isPrivate ? Mocha.yellow : Mocha.overlay0
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                        }
                        Text {
                            Layout.fillWidth: true
                            text: repoRow.modelData.name
                            color: repoRow.containsMouse ? Mocha.mauve : Mocha.text
                            font.family: Kirigami.Theme.defaultFont.family
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            visible: !!repoRow.modelData.primaryLanguage
                            width: 8; height: 8; radius: 4
                            color: repoRow.modelData.primaryLanguage ? (repoRow.modelData.primaryLanguage.color || Mocha.overlay0) : "transparent"
                        }
                        Text {
                            visible: !!repoRow.modelData.primaryLanguage
                            text: repoRow.modelData.primaryLanguage ? repoRow.modelData.primaryLanguage.name : ""
                            color: Mocha.subtext0
                            font.family: Kirigami.Theme.defaultFont.family
                            font.pixelSize: 12
                        }
                        Text {
                            Layout.preferredWidth: 60
                            horizontalAlignment: Text.AlignRight
                            text: gh.ago(repoRow.modelData.pushedAt)
                            color: Mocha.overlay0
                            font.family: Kirigami.Theme.defaultFont.family
                            font.pixelSize: 12
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: repoList.count === 0
                text: gh.loading ? "Loading repositories…" : "No repositories"
                color: Mocha.overlay0
                font.family: Kirigami.Theme.defaultFont.family
                font.pixelSize: 12
            }
        }
    }
}
