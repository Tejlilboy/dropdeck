import QtQuick
import QtQuick.Layouts
import "mocha.js" as Mocha
import "units.js" as Units

// GitHub tab of the clock sheet.
//  top:    recently pushed repos (hover one to select it), with a local sync badge
//  bottom: the selected repo's local sync status + Push, its latest commits, quick actions
// Remote data: one `gh api graphql` call (GitHub class in clocksheet.py), cached on disk.
// Local data: clones found in %USERPROFILE% and the WSL home, re-scanned every time the tab opens.
Item {
    id: gh

    required property QtObject github   // bridge.github
    property bool active: false
    property int cardRadius: Math.round(Units.gridUnit * 0.75)

    property var viewer: null
    property var local: ({})           // repoName -> {path, branch, changed, ahead, behind}
    property string error: ""
    property bool loading: false
    property double fetchedAt: 0
    property double now: Date.now()
    property int selected: 0
    property string pushing: ""
    property string flash: ""

    readonly property int refreshMs: 60 * 1000
    readonly property string setup: github.setupState
    readonly property bool needsSetup: ["consent", "missing", "installing", "signedOut", "signingIn"].includes(setup)
    readonly property var repos: viewer ? viewer.repositories.nodes : []
    readonly property var repo: repos.length ? repos[Math.min(selected, repos.length - 1)] : null
    readonly property var repoLocal: repo ? local[repo.name] : undefined
    readonly property var commits: repo && repo.defaultBranchRef && repo.defaultBranchRef.target.history
                                   ? repo.defaultBranchRef.target.history.nodes : []

    function ago(iso) {
        const s = Math.max(0, (now - new Date(iso).getTime()) / 1000);
        if (s < 60) return "just now";
        if (s < 3600) return Math.floor(s / 60) + "m ago";
        if (s < 86400) return Math.floor(s / 3600) + "h ago";
        if (s < 86400 * 30) return Math.floor(s / 86400) + "d ago";
        return Qt.formatDate(new Date(iso), "MMM d");
    }
    function syncInfo(st) {
        if (!st) return { text: "", color: theme.overlay0 };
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
            if (active) github.scanLocal(viewer.login);
        } catch (e) {
            error = "Unexpected reply from GitHub: " + e.message;
        }
    }
    // Not forced: clocksheet.py answers from its cache if it's under 5 minutes old.
    function refresh(force) {
        loading = true;
        github.refresh(!!force);
    }
    function showFlash(text) {
        flash = text;
        flashTimer.restart();
    }

    Component.onCompleted: {
        const cached = github.cached();
        if (cached) apply(cached);
    }
    // Remote data and local scans run only while this tab is visible.
    onActiveChanged: {
        now = Date.now();
        if (!active) return;
        if (setup !== "ready") {  // first visit this session, or still being set up
            github.checkSetup();
            return;
        }
        if (viewer) github.scanLocal(viewer.login);
        if (now - fetchedAt > refreshMs) refresh(false);
    }

    Connections {
        target: gh.github
        function onDataReady(json) { gh.apply(json); gh.fetchedAt = Date.now(); gh.loading = false; }
        function onFailed(msg) { gh.error = msg; gh.loading = false; }
        function onSetupChanged() {
            if (!gh.github.allowed) {  // access taken back: forget everything shown
                gh.viewer = null; gh.local = ({}); gh.error = ""; gh.fetchedAt = 0;
                return;
            }
            if (gh.setup === "" && gh.active) { gh.github.checkSetup(); return; }
            if (gh.setup !== "ready" || !gh.active) return;
            if (gh.viewer) gh.github.scanLocal(gh.viewer.login);
            gh.refresh(gh.error !== "" || !gh.viewer);
        }
        function onLocalReady(json) { gh.local = JSON.parse(json); }
        function onPushDone(name, ok, msg) {
            gh.pushing = "";
            gh.showFlash(ok ? "Pushed " + name : msg);
            if (gh.viewer) gh.github.scanLocal(gh.viewer.login);
            if (ok) gh.refresh(true);
        }
    }
    Timer { interval: 30000; running: gh.active; repeat: true; onTriggered: gh.now = Date.now() }
    Timer { id: flashTimer; interval: 2500; onTriggered: gh.flash = "" }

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
            color: act.pressed ? theme.surface1 : act.containsMouse ? theme.surface0 : theme.crust
            border.color: theme.surface0
        }
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 5
            Icon {
                name: act.iconName
                color: act.containsMouse ? theme.accent : theme.subtext0
                strokeWidth: 2.5
                Layout.preferredWidth: 13
                Layout.preferredHeight: 13
            }
            Text {
                text: act.text
                color: act.containsMouse ? theme.text : theme.subtext1
                font.pixelSize: 11
                font.bold: true
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Units.largeSpacing

        // ── Repos card ──────────────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: gh.cardRadius
            color: theme.base
            border.color: theme.surface0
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
                        color: repoRow.isSel ? theme.surface0 : "transparent"
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Icon {
                            name: repoRow.modelData.isPrivate ? "lock" : "git-branch"
                            color: repoRow.modelData.isPrivate ? Mocha.yellow : theme.overlay0
                            strokeWidth: 2.5
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                        }
                        Text {
                            Layout.fillWidth: true
                            text: repoRow.modelData.name
                            color: repoRow.isSel ? theme.text : theme.subtext1
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            visible: repoRow.sync.text.length > 0
                            implicitWidth: badge.implicitWidth + 12
                            implicitHeight: 18
                            radius: 9
                            color: theme.crust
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
                            color: repoRow.modelData.primaryLanguage ? (repoRow.modelData.primaryLanguage.color || theme.overlay0) : "transparent"
                        }
                        Text {
                            visible: !!repoRow.modelData.primaryLanguage
                            text: repoRow.modelData.primaryLanguage ? repoRow.modelData.primaryLanguage.name : ""
                            color: theme.subtext0
                            font.pixelSize: 12
                        }
                        Text {
                            Layout.preferredWidth: 56
                            horizontalAlignment: Text.AlignRight
                            text: gh.ago(repoRow.modelData.pushedAt)
                            color: theme.overlay0
                            font.pixelSize: 12
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: repoList.count === 0
                text: gh.setup === "checking" ? "Checking GitHub CLI…"
                      : gh.loading ? "Loading repositories…" : (gh.error || "No repositories")
                color: gh.error ? theme.subtext0 : theme.overlay0
                font.pixelSize: 12
            }
        }

        // ── Selected repo card: sync + commits + quick actions ──────────────
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: detailCol.implicitHeight + Units.largeSpacing * 2
            radius: gh.cardRadius
            color: theme.base
            border.color: theme.surface0

            ColumnLayout {
                id: detailCol
                anchors.fill: parent
                anchors.margins: Units.largeSpacing
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: gh.repo ? gh.repo.name : "—"
                        color: theme.text
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: gh.flash || gh.syncSentence(gh.repoLocal)
                        color: gh.flash ? theme.text : theme.subtext0
                        font.pixelSize: 12
                    }
                    Action {
                        visible: !!gh.repoLocal && gh.repoLocal.ahead > 0
                        text: gh.pushing === (gh.repo ? gh.repo.name : "") ? "Pushing…" : "Push"
                        iconName: "arrow-up"
                        enabled: gh.pushing === ""
                        onClicked: {
                            gh.pushing = gh.repo.name;
                            gh.github.push(gh.repo.name, gh.repoLocal.path);
                        }
                    }
                    NavButton {
                        iconName: "refresh"
                        implicitHeight: 24
                        onClicked: gh.refresh(true)
                        opacity: gh.loading ? 0.5 : 1
                    }
                }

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
                                color: theme.overlay0
                                font.family: "Consolas"
                                font.pixelSize: 11
                            }
                            Text {
                                Layout.fillWidth: true
                                text: commitRow.modelData.messageHeadline
                                color: commitRow.containsMouse ? theme.text : theme.subtext1
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            Text {
                                text: gh.ago(commitRow.modelData.committedDate)
                                color: theme.overlay0
                                font.pixelSize: 11
                            }
                        }
                    }
                }
                Text {
                    visible: gh.repo !== null && gh.commits.length === 0
                    text: "No commits yet"
                    color: theme.overlay0
                    font.pixelSize: 12
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 6
                    Action {
                        text: "New repo"
                        iconName: "plus"
                        onClicked: Qt.openUrlExternally("https://github.com/new")
                    }
                    Action {
                        text: "Profile"
                        iconName: "user"
                        onClicked: Qt.openUrlExternally("https://github.com/" + (gh.viewer ? gh.viewer.login : ""))
                    }
                    Action {
                        text: "Site"
                        iconName: "globe"
                        onClicked: Qt.openUrlExternally("https://" + (gh.viewer ? gh.viewer.login.toLowerCase() : "") + ".github.io")
                    }
                    Item { Layout.fillWidth: true }
                    Action {
                        text: "Copy clone URL"
                        iconName: "copy"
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

    // ── Setup guide: install GitHub CLI, sign in with the browser ───────────
    Rectangle {
        id: setupCard
        anchors.fill: parent
        visible: gh.needsSetup
        radius: gh.cardRadius
        color: theme.base
        border.color: theme.surface0

        readonly property int step: gh.setup === "consent" ? 1 : gh.setup === "missing" || gh.setup === "installing" ? 2 : 3

        MouseArea { anchors.fill: parent; onWheel: wheel => wheel.accepted = true }

        component Step: RowLayout {
            id: stepRow
            property int number
            property string text
            readonly property bool done: setupCard.step > number
            readonly property bool current: setupCard.step === number
            spacing: 6
            Rectangle {
                implicitWidth: 20; implicitHeight: 20; radius: 10
                color: stepRow.current ? theme.surface1 : theme.crust
                border.color: stepRow.current || stepRow.done ? theme.overlay0 : theme.surface0
                Text {
                    anchors.centerIn: parent
                    text: stepRow.done ? "✓" : stepRow.number
                    color: stepRow.done ? Mocha.green : stepRow.current ? theme.text : theme.overlay0
                    font.pixelSize: 11
                    font.bold: true
                }
            }
            Text {
                text: stepRow.text
                color: stepRow.current ? theme.text : theme.subtext0
                font.pixelSize: 12
                font.bold: stepRow.current
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 440)
            spacing: 12

            RowLayout {
                spacing: 10
                Icon { name: "git-branch"; color: theme.accent; strokeWidth: 2.5; Layout.preferredWidth: 22; Layout.preferredHeight: 22 }
                Text { text: "Connect GitHub"; color: theme.text; font.bold: true; font.pixelSize: 17 }
            }

            RowLayout {
                spacing: 14
                Step { number: 1; text: "Allow access" }
                Step { number: 2; text: "Install GitHub CLI" }
                Step { number: 3; text: "Sign in" }
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: theme.subtext1
                lineHeight: 1.15
                text: ({
                    consent: "This tab can show your recent repositories, commits and unpushed work. To do that, "
                             + "Clock Sheet would use GitHub CLI on this PC, including a sign-in it may already have, "
                             + "to read your repositories (and push only when you click Push), and look through your "
                             + "user folder and WSL home for local copies. Nothing is sent anywhere except GitHub. "
                             + "Nothing happens until you allow it, and you can take it back in Settings.",
                    missing: "This tab shows your recent repositories, commits and unpushed work. It connects through "
                             + "GitHub CLI, GitHub's free official tool, so your password never touches this app.",
                    installing: "Installing GitHub CLI with winget. If Windows asks for permission, choose Yes. "
                                + "This can take a minute.",
                    signedOut: "GitHub CLI is installed. Sign in once with your browser; GitHub CLI keeps the "
                               + "sign-in, and you can revoke it any time in your GitHub settings.",
                    signingIn: gh.github.deviceCode
                               ? "Your browser opened github.com/login/device. Paste this code there (it's already "
                                 + "copied), then approve. This tab updates by itself."
                               : "Starting sign-in…"
                })[gh.setup] || ""
            }

            RowLayout {
                visible: gh.setup === "signingIn" && gh.github.deviceCode !== ""
                spacing: 10
                Rectangle {
                    implicitWidth: codeText.implicitWidth + 28
                    implicitHeight: 40
                    radius: 10
                    color: theme.crust
                    border.color: theme.surface1
                    Text {
                        id: codeText
                        anchors.centerIn: parent
                        text: gh.github.deviceCode
                        color: theme.text
                        font.family: "Consolas"
                        font.pixelSize: 22
                        font.bold: true
                        font.letterSpacing: 2
                    }
                }
                Chip {
                    text: "Copy code"
                    onClicked: { gh.github.copyText(gh.github.deviceCode); text = "Copied"; }
                }
                Chip {
                    text: "Open page"
                    onClicked: Qt.openUrlExternally("https://github.com/login/device")
                }
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.Wrap
                text: gh.github.setupMessage
                color: theme.text
                font.bold: true
                font.pixelSize: 12
            }

            RowLayout {
                spacing: 6
                Chip {
                    selected: true
                    text: ({ consent: "Allow", missing: "Install GitHub CLI", installing: "Installing…",
                             signedOut: "Sign in with browser", signingIn: "Cancel" })[gh.setup] || ""
                    enabled: gh.setup !== "installing"
                    opacity: enabled ? 1 : 0.5
                    onClicked: {
                        if (gh.setup === "consent") gh.github.setAllowed(true);
                        else if (gh.setup === "missing") gh.github.installGh();
                        else if (gh.setup === "signedOut") gh.github.signIn();
                        else if (gh.setup === "signingIn") gh.github.cancelSignIn();
                    }
                }
                Chip {
                    visible: gh.setup === "missing"
                    text: "Download page"
                    onClicked: Qt.openUrlExternally("https://cli.github.com")
                }
                Item { Layout.fillWidth: true }
                Chip {
                    text: "Hide this tab"
                    onClicked: appSettings.showGitHub = false
                }
            }
        }
    }
}