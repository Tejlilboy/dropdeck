import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../clock-hub/contents/ui"
import "../clock-hub/contents/ui/mocha.js" as Mocha

// GitHub tab of the clock sheet.
//  top:    recently pushed repos (hover one to select it), with a local sync badge
//  bottom: the selected repo's local sync status + Push, its latest commits, quick actions
// Remote data: one `gh api graphql` call (GitHub class in searchbar.py), cached on disk.
// Local data: clones of your repos found under $HOME, re-scanned every time the tab opens.
Item {
    id: gh

    required property QtObject github   // bridge.github
    property bool active: false
    property int cardRadius: Math.round(Kirigami.Units.gridUnit * 0.75)

    property var viewer: null
    property var local: ({})           // repoName -> {path, branch, changed, ahead, behind}
    property string error: ""
    property bool loading: false
    property double fetchedAt: 0
    property double now: Date.now()
    property int selected: 0
    property string pushing: ""        // repo name being pushed
    property string flash: ""          // short feedback ("Copied clone URL", "Pushed", errors)

    readonly property int refreshMs: 5 * 60 * 1000
    readonly property var repos: viewer ? viewer.repositories.nodes : []
    readonly property var repo: repos.length ? repos[Math.min(selected, repos.length - 1)] : null
    readonly property var repoLocal: repo ? local[repo.name] : undefined
    readonly property var commits: repo && repo.defaultBranchRef && repo.defaultBranchRef.target.history
                                   ? repo.defaultBranchRef.target.history.nodes : []

    // ── Helpers ─────────────────────────────────────────────────────────────
    function ago(iso) {
        const s = Math.max(0, (now - new Date(iso).getTime()) / 1000);
        if (s < 60) return "just now";
        if (s < 3600) return Math.floor(s / 60) + "m ago";
        if (s < 86400) return Math.floor(s / 3600) + "h ago";
        if (s < 86400 * 30) return Math.floor(s / 86400) + "d ago";
        return Qt.formatDate(new Date(iso), "MMM d");
    }
    // Short badge + color for a repo's local state (undefined = not cloned here).
    function syncInfo(st) {
        if (!st) return { text: "", color: Mocha.overlay0 };
        if (st.ahead > 0) return { text: "↑" + st.ahead, color: Mocha.peach };
        if (st.changed > 0) return { text: "●" + st.changed, color: Mocha.yellow };
        if (st.behind > 0) return { text: "↓" + st.behind, color: Mocha.sky };
        return { text: "✓", color: Mocha.green };
    }
    function syncSentence(st) {
        if (!st) return "Not cloned on this PC";
        const parts = [];
        if (st.changed > 0) parts.push(st.changed + (st.changed === 1 ? " uncommitted change" : " uncommitted changes"));
        if (st.ahead > 0) parts.push(st.ahead + (st.ahead === 1 ? " commit to push" : " commits to push"));
        if (st.behind > 0) parts.push(st.behind + " behind");
        return parts.length ? parts.join(" · ") : "Synced with GitHub";
    }
    function apply(json) {
        try {
            const parsed = JSON.parse(json);
            if (parsed.errors) throw new Error(parsed.errors[0].message);
            viewer = parsed.data.viewer;
            error = "";
            github.scanLocal(viewer.login);
        } catch (e) {
            error = "Unexpected reply from GitHub: " + e.message;
        }
    }
    function refresh() {
        loading = true;
        github.refresh();
    }
    function showFlash(text) {
        flash = text;
        flashTimer.restart();
    }

    Component.onCompleted: {
        const cached = github.cached();
        if (cached) apply(cached);
    }
    onActiveChanged: {
        now = Date.now();
        if (!active) return;
        if (viewer) github.scanLocal(viewer.login);          // local status is cheap: always fresh
        if (now - fetchedAt > refreshMs) refresh();
    }

    Connections {
        target: gh.github
        function onDataReady(json) { gh.apply(json); gh.fetchedAt = Date.now(); gh.loading = false; }
        function onFailed(msg) { gh.error = msg; gh.loading = false; }
        function onLocalReady(json) { gh.local = JSON.parse(json); }
        function onPushDone(name, ok, msg) {
            gh.pushing = "";
            gh.showFlash(ok ? "Pushed " + name : msg);
            if (gh.viewer) gh.github.scanLocal(gh.viewer.login);
            if (ok) gh.refresh();
        }
    }
    Timer { interval: 30000; running: gh.active; repeat: true; onTriggered: gh.now = Date.now() }
    Timer { id: flashTimer; interval: 2500; onTriggered: gh.flash = "" }

    // Small pill text button used for quick actions
    component Action: MouseArea {
        id: act
        property string text
        property string iconName
        implicitHeight: 26
        implicitWidth: row.implicitWidth + 18
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: act.pressed ? Mocha.surface1 : act.containsMouse ? Mocha.surface0 : Mocha.crust
            border.color: Mocha.surface0
        }
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 5
            Kirigami.Icon {
                source: act.iconName
                isMask: true
                color: act.containsMouse ? Mocha.accent : Mocha.subtext0
                Layout.preferredWidth: 13
                Layout.preferredHeight: 13
            }
            Text {
                text: act.text
                color: act.containsMouse ? Mocha.accent : Mocha.subtext1
                font.family: Kirigami.Theme.defaultFont.family
                font.pixelSize: 11
                font.bold: true
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        // ── Repos card ──────────────────────────────────────────────────────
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
                    required property int index
                    readonly property bool isSel: index === gh.selected
                    readonly property var sync: gh.syncInfo(gh.local[modelData.name])
                    width: ListView.view.width
                    height: 30
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: gh.selected = index
                    onClicked: Qt.openUrlExternally(modelData.url)

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: repoRow.isSel ? Mocha.surface0 : "transparent"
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
                            color: repoRow.isSel ? Mocha.accent : Mocha.text
                            font.family: Kirigami.Theme.defaultFont.family
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        // Local sync badge (only for repos cloned on this PC)
                        Rectangle {
                            visible: repoRow.sync.text.length > 0
                            implicitWidth: badge.implicitWidth + 12
                            implicitHeight: 18
                            radius: 9
                            color: Mocha.crust
                            border.color: repoRow.sync.color
                            Text {
                                id: badge
                                anchors.centerIn: parent
                                text: repoRow.sync.text
                                color: repoRow.sync.color
                                font.pixelSize: 11
                                font.bold: true
                            }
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
                            Layout.preferredWidth: 56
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
                text: gh.loading ? "Loading repositories…" : (gh.error || "No repositories")
                color: gh.error ? Mocha.red : Mocha.overlay0
                font.family: Kirigami.Theme.defaultFont.family
                font.pixelSize: 12
            }
        }

        // ── Selected repo card: sync + commits + quick actions ──────────────
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: detailCol.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: gh.cardRadius
            color: Mocha.base
            border.color: Mocha.surface0

            ColumnLayout {
                id: detailCol
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: 6

                // Sync status line
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: gh.repo ? gh.repo.name : "—"
                        color: Mocha.accent
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pixelSize: 13
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: gh.flash || gh.syncSentence(gh.repoLocal)
                        color: gh.flash ? Mocha.text : gh.syncInfo(gh.repoLocal).color
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pixelSize: 12
                    }
                    Action {
                        visible: !!gh.repoLocal && gh.repoLocal.ahead > 0
                        text: gh.pushing === (gh.repo ? gh.repo.name : "") ? "Pushing…" : "Push"
                        iconName: "go-up-symbolic"
                        enabled: gh.pushing === ""
                        onClicked: {
                            gh.pushing = gh.repo.name;
                            gh.github.push(gh.repo.name, gh.repoLocal.path);
                        }
                    }
                    NavButton {
                        iconName: "view-refresh-symbolic"
                        implicitHeight: 24
                        onClicked: gh.refresh()
                        opacity: gh.loading ? 0.5 : 1
                    }
                }

                // Latest commits on the default branch
                Repeater {
                    model: gh.commits
                    delegate: MouseArea {
                        id: commitRow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 20
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally(modelData.url)
                        RowLayout {
                            anchors.fill: parent
                            spacing: 8
                            Text {
                                text: commitRow.modelData.abbreviatedOid
                                color: Mocha.overlay0
                                font.family: "monospace"
                                font.pixelSize: 11
                            }
                            Text {
                                Layout.fillWidth: true
                                text: commitRow.modelData.messageHeadline
                                color: commitRow.containsMouse ? Mocha.accent : Mocha.subtext1
                                font.family: Kirigami.Theme.defaultFont.family
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            Text {
                                text: gh.ago(commitRow.modelData.committedDate)
                                color: Mocha.overlay0
                                font.family: Kirigami.Theme.defaultFont.family
                                font.pixelSize: 11
                            }
                        }
                    }
                }
                Text {
                    visible: gh.repo !== null && gh.commits.length === 0
                    text: "No commits yet"
                    color: Mocha.overlay0
                    font.pixelSize: 12
                }

                // Quick actions
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 6
                    Action {
                        text: "New repo"
                        iconName: "list-add-symbolic"
                        onClicked: Qt.openUrlExternally("https://github.com/new")
                    }
                    Action {
                        text: "Profile"
                        iconName: "user-symbolic"
                        onClicked: Qt.openUrlExternally("https://github.com/" + (gh.viewer ? gh.viewer.login : ""))
                    }
                    Action {
                        text: "Site"
                        iconName: "globe-symbolic"
                        onClicked: Qt.openUrlExternally("https://" + (gh.viewer ? gh.viewer.login.toLowerCase() : "") + ".github.io")
                    }
                    Item { Layout.fillWidth: true }
                    Action {
                        text: "Copy clone URL"
                        iconName: "edit-copy-symbolic"
                        enabled: gh.repo !== null
                        onClicked: {
                            gh.github.copyText(gh.repo.url + ".git");
                            gh.showFlash("Copied " + gh.repo.name + " clone URL");
                        }
                    }
                }
            }
        }
    }
}
