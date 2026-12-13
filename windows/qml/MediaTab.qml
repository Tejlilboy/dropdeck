import QtQuick
import QtQuick.Layouts
import "units.js" as Units

// Media page: whatever Windows' media controls see (YouTube / YouTube Music in a browser,
// Spotify, ...): cover, title, progress with seeking, play/pause and skips, and volume for the
// playing app and the whole system. Data: the Media object in dropdeck.py.
// Lyrics (opt-in, from lrclib.net) fill the gap under the title: the Lyrics object in dropdeck.py.
Item {
    id: page

    required property QtObject media   // bridge.media
    required property QtObject lyrics  // bridge.lyrics
    property int cardRadius: Math.round(Units.gridUnit * 0.75)
    readonly property var s: media.state
    readonly property bool has: s.hasSession === true
    // Skipping a song drops the browser's media session for a moment: show a placeholder player
    // (for up to 5 s, see MEDIA_GAP_S) instead of "Nothing playing".
    readonly property bool switching: !has && s.switching === true

    // Position between updates: the app reports position + when, and we count forward while playing.
    property double now: Date.now()
    Timer {
        interval: page.lyrics.status === "synced" ? 200 : 500 // lyric lines need a finer clock
        repeat: true
        running: page.visible && page.s.playing === true
        onTriggered: page.now = Date.now()
    }
    readonly property real duration: s.duration || 0
    readonly property real position: {
        let p = s.position || 0;
        if (s.playing && s.updatedAt > 0) p += Math.max(0, now - s.updatedAt) / 1000 * (s.rate || 1);
        return duration > 0 ? Math.min(p, duration) : p;
    }
    // After a seek, show where we asked for until the app reports back.
    property real pendingSeek: -1
    Timer { id: seekHold; interval: 1500; onTriggered: page.pendingSeek = -1 }

    function askLyrics(show) { lyricsAsk.visible = show; }
    readonly property real shownPosition: pendingSeek >= 0 ? pendingSeek : position

    // ---- Lyrics ----
    readonly property string lyricsStatus: lyrics.allowed && has ? lyrics.status : "off"
    readonly property bool lyricsShown: ["synced", "plain", "instrumental", "loading", "error"].includes(lyricsStatus)
    readonly property int lyricLine: {      // last line that has started (-1 before the first)
        const lines = lyrics.lines;
        if (lyricsStatus !== "synced" || !lines.length) return -1;
        const t = shownPosition + 0.3;      // a touch early reads better
        let lo = 0, hi = lines.length - 1, found = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (lines[mid].t <= t) { found = mid; lo = mid + 1; } else hi = mid - 1;
        }
        return found;
    }

    function clock(sec) {
        sec = Math.max(0, Math.floor(sec));
        const h = Math.floor(sec / 3600), m = Math.floor(sec / 60) % 60, x = sec % 60;
        const ss = (x < 10 ? "0" : "") + x;
        return h > 0 ? h + ":" + (m < 10 ? "0" : "") + m + ":" + ss : m + ":" + ss;
    }

    component RoundButton: MouseArea {
        id: rb
        property string iconName
        property real size: 34
        property bool primary: false
        implicitWidth: size
        implicitHeight: size
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        opacity: enabled ? 1 : 0.35
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: rb.primary ? (rb.pressed ? theme.subtext1 : theme.text)
                              : (rb.pressed ? theme.surface1 : rb.containsMouse ? theme.surface0 : "transparent")
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        Icon {
            anchors.centerIn: parent
            width: rb.size * 0.46
            height: width
            name: rb.iconName
            strokeWidth: 2.4
            color: rb.primary ? theme.mantle : rb.containsMouse ? theme.text : theme.subtext1
        }
    }

    // Progress bar with times (seekable when the app allows it).
    component Progress: ColumnLayout {
        spacing: 0
        Bar {
            Layout.fillWidth: true
            interactive: page.s.canSeek === true
            value: page.duration > 0 ? page.shownPosition / page.duration : 0
            onReleased: v => {
                page.pendingSeek = v * page.duration;
                seekHold.restart();
                page.media.seek(page.pendingSeek);
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: page.clock(page.shownPosition); color: theme.overlay0; font.pixelSize: 11 }
            Item { Layout.fillWidth: true }
            Text { text: page.clock(page.duration); color: theme.overlay0; font.pixelSize: 11 }
        }
    }
    component Controls: RowLayout {
        property bool compact: false
        spacing: compact ? 4 : 10
        RoundButton { size: compact ? 30 : 34; iconName: "skip-back"; enabled: page.s.canPrev === true; onClicked: page.media.previous() }
        RoundButton {
            size: compact ? 36 : 44
            primary: true
            iconName: page.s.playing ? "pause" : "play"
            enabled: page.s.canPlayPause !== false
            onClicked: page.media.playPause()
        }
        RoundButton { size: compact ? 30 : 34; iconName: "skip-forward"; enabled: page.s.canNext === true; onClicked: page.media.next() }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Units.largeSpacing

        // ── Now playing ─────────────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: page.cardRadius
            color: theme.base
            border.color: theme.surface0

            // ── Placeholder while the next song loads ──
            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                visible: page.switching
                spacing: 14
                SequentialAnimation on opacity { // slow pulse, only while shown
                    running: page.switching && page.visible
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.45; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.45; to: 1; duration: 700; easing.type: Easing.InOutSine }
                }
                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    readonly property real side: Math.min(176, parent.height)
                    Layout.preferredWidth: side; Layout.preferredHeight: side
                    radius: 10
                    color: theme.surface0
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 10
                    Rectangle { Layout.preferredWidth: 56; Layout.preferredHeight: 12; radius: 6; color: theme.surface0 }
                    Rectangle { Layout.fillWidth: true; Layout.maximumWidth: 220; Layout.preferredHeight: 18; radius: 9; color: theme.surface0 }
                    Rectangle { Layout.fillWidth: true; Layout.maximumWidth: 140; Layout.preferredHeight: 13; radius: 6.5; color: theme.surface0 }
                    Item { Layout.preferredHeight: 10 }
                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 6; radius: 3; color: theme.surface0 }
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 14
                        Rectangle { Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13; color: theme.surface0 }
                        Rectangle { Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 22; color: theme.surface0 }
                        Rectangle { Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13; color: theme.surface0 }
                    }
                }
            }

            ColumnLayout {
                anchors.centerIn: parent
                visible: !page.has && !page.switching
                spacing: 6
                Icon { Layout.alignment: Qt.AlignHCenter; name: "music"; color: theme.overlay0; width: 28; height: 28 }
                Text { Layout.alignment: Qt.AlignHCenter; text: "Nothing playing"; color: theme.text; font.bold: true; font.pixelSize: 15 }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: 320
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: "Play something in YouTube, YouTube Music, Spotify or any app that shows up in Windows' media controls."
                    color: theme.subtext0
                    font.pixelSize: 12
                }

                // Start music again: YouTube Music in the browser that last played (signed in there).
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 10
                    spacing: 10
                    RoundButton {
                        size: 44
                        primary: true
                        iconName: "play"
                        onClicked: page.media.openYouTubeMusic(false)
                    }
                    ColumnLayout {
                        spacing: 0
                        Text { text: "Resume YouTube Music"; color: theme.text; font.bold: true }
                        Text {
                            text: "YouTube Music" + (page.media.launch.browser ? " in " + page.media.launch.browser : "")
                            color: theme.overlay0
                            font.pixelSize: 12
                        }
                    }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 4
                    Chip { text: "Play liked music"; onClicked: page.media.openYouTubeMusic(true) }
                    Chip {
                        visible: page.media.launch.app !== ""
                        text: "Open " + page.media.launch.app
                        onClicked: page.media.openLastApp()
                    }
                }
            }

            Rectangle { // asks before anything is sent to lrclib.net
                id: lyricsAsk
                z: 2
                visible: false
                anchors.fill: parent
                radius: page.cardRadius
                color: theme.base
                border.color: theme.surface1
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 40, 420)
                    spacing: 8
                    Text { text: "Show lyrics?"; color: theme.text; font.bold: true; font.pixelSize: 15 }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        color: theme.subtext0
                        font.pixelSize: 12
                        text: "Lyrics come from lrclib.net, a free, open lyrics library. To find them, Dropdeck sends "
                              + "the title, artist, album and length of the song that's playing, and nothing else."
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        color: theme.subtext0
                        font.pixelSize: 12
                        text: "Each song is looked up once and kept on this PC: at most 1,000 songs (about 5 MB), "
                              + "and anything you haven't played for 30 days is removed. Turn it off or clear it any time in Settings."
                    }
                    RowLayout {
                        spacing: 6
                        Chip {
                            text: "Turn on lyrics"
                            selected: true
                            onClicked: { appSettings.lyricsAsked = true; page.lyrics.setAllowed(true); lyricsAsk.visible = false; }
                        }
                        Chip {
                            text: "No thanks"
                            onClicked: { appSettings.lyricsAsked = true; lyricsAsk.visible = false; }
                        }
                    }
                }
            }

            // With lyrics on, the controls move to one row across the bottom so the lyrics get the
            // whole height beside the cover.
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8
                visible: page.has

            RowLayout {
                id: topRow
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                CoverImage {
                    id: cover
                    readonly property real room: Math.min(176, topRow.height)
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: aspect > 1.3 ? Math.min(200, room * aspect) : room
                    Layout.preferredHeight: aspect > 1.3 ? Math.round(Layout.preferredWidth / aspect) : Layout.preferredWidth
                    source: page.s.cover || ""
                    backdrop: theme.base
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4

                    // Source app, or a picker when several apps are playing.
                    RowLayout {
                        spacing: 4
                        Repeater {
                            model: (page.s.sessions || []).length > 1 ? page.s.sessions : []
                            delegate: Chip {
                                required property var modelData
                                text: modelData.name
                                selected: modelData.id === page.s.id
                                onClicked: page.media.selectSession(modelData.id)
                            }
                        }
                        Icon {
                            visible: (page.s.sessions || []).length <= 1
                            name: "app-window"; color: theme.overlay0; strokeWidth: 2.4
                            Layout.preferredWidth: 13; Layout.preferredHeight: 13
                        }
                        Text {
                            visible: (page.s.sessions || []).length <= 1
                            text: page.s.source || ""
                            color: theme.overlay0
                            font.pixelSize: 12
                            font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        Chip {
                            visible: !page.lyrics.allowed && !appSettings.lyricsAsked
                            text: "Show lyrics"
                            onClicked: page.askLyrics(true)
                        }
                    }

                    Item { Layout.fillHeight: true; visible: !page.lyricsShown }
                    Text {
                        Layout.fillWidth: true
                        text: page.s.title || "Untitled"
                        color: theme.text
                        font.pixelSize: 17
                        font.bold: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: page.s.artist || ""
                        color: theme.subtext1
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== "" && text !== page.s.title && !page.lyricsShown
                        text: page.s.album || ""
                        color: theme.overlay0
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Item { Layout.fillHeight: true; visible: !page.lyricsShown }

                    // ---- Lyrics ----
                    Item {
                        id: lyricsBox
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 66 // previous, current and next line
                        Layout.topMargin: 2
                        visible: page.lyricsShown
                        clip: true

                        Text { // loading / instrumental / error
                            anchors.verticalCenter: parent.verticalCenter
                            visible: page.lyricsStatus !== "synced" && page.lyricsStatus !== "plain"
                            text: page.lyricsStatus === "loading" ? "Looking up lyrics…"
                                : page.lyricsStatus === "instrumental" ? "♪  Instrumental"
                                : "Couldn't reach lrclib.net for lyrics."
                            color: theme.overlay0
                            font.pixelSize: 12
                        }

                        ListView { // synced: the current line sits a third of the way down (one
                                   // earlier line above it, room below for lines that wrap)
                            id: lyricList
                            anchors.fill: parent
                            visible: page.lyricsStatus === "synced"
                            model: page.lyricsStatus === "synced" ? page.lyrics.lines : []
                            interactive: false
                            currentIndex: Math.max(0, page.lyricLine)
                            highlightRangeMode: ListView.StrictlyEnforceRange
                            preferredHighlightBegin: Math.max(22, Math.round(height * 0.34 - 10))
                            preferredHighlightEnd: preferredHighlightBegin + 20
                            highlightMoveDuration: 350
                            highlightFollowsCurrentItem: true
                            spacing: 3
                            delegate: Text {
                                required property var modelData
                                required property int index
                                readonly property bool current: index === page.lyricLine
                                width: lyricList.width
                                text: modelData.text !== "" ? modelData.text : "♪"
                                wrapMode: Text.Wrap
                                font.pixelSize: 14
                                font.bold: current
                                color: current ? theme.text : index < page.lyricLine ? theme.overlay0 : theme.subtext0
                                opacity: Math.max(0.35, 1 - Math.abs(index - page.lyricLine) * 0.18)
                                Behavior on opacity { NumberAnimation { duration: 200 } }
                            }
                        }

                        // Soft edges instead of half-cut lines.
                        Rectangle {
                            z: 1
                            visible: page.lyricsStatus === "synced"
                            anchors { left: parent.left; right: parent.right; top: parent.top }
                            height: Math.min(14, lyricsBox.height * 0.12)
                            gradient: Gradient {
                                GradientStop { position: 0; color: theme.base }
                                GradientStop { position: 1; color: Qt.alpha(theme.base, 0) }
                            }
                        }
                        Rectangle {
                            z: 1
                            visible: page.lyricsStatus === "synced" || page.lyricsStatus === "plain"
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: Math.min(18, lyricsBox.height * 0.14)
                            gradient: Gradient {
                                GradientStop { position: 0; color: Qt.alpha(theme.base, 0) }
                                GradientStop { position: 1; color: theme.base }
                            }
                        }

                        Flickable { // plain text, no timings: scroll it yourself
                            id: plainFlick
                            anchors.fill: parent
                            visible: page.lyricsStatus === "plain"
                            contentHeight: plainText.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds
                            Text {
                                id: plainText
                                width: plainFlick.width
                                text: page.lyricsStatus === "plain" ? page.lyrics.plain : ""
                                wrapMode: Text.Wrap
                                color: theme.subtext0
                                font.pixelSize: 13
                                lineHeight: 1.15
                            }
                        }
                    }

                    Progress { Layout.fillWidth: true; visible: !page.lyricsShown && page.duration > 0 }
                    Controls { Layout.alignment: Qt.AlignHCenter; visible: !page.lyricsShown }
                }
            }

            RowLayout { // lyrics on: controls and progress share one row under everything
                Layout.fillWidth: true
                visible: page.lyricsShown
                spacing: 12
                Controls { compact: true }
                Progress { Layout.fillWidth: true; visible: page.duration > 0 }
            }
            }
        }

        // ── Volume ──────────────────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: volCol.implicitHeight + 20
            radius: page.cardRadius
            color: theme.base
            border.color: theme.surface0

            ColumnLayout {
                id: volCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 4

                component VolumeRow: RowLayout {
                    id: vr
                    property string iconName
                    property string label
                    property real value
                    property bool muted: false
                    signal adjusted(real v)
                    signal iconClicked()
                    spacing: 8
                    MouseArea {
                        implicitWidth: 22; implicitHeight: 22
                        cursorShape: Qt.PointingHandCursor
                        onClicked: vr.iconClicked()
                        Icon { anchors.centerIn: parent; width: 16; height: 16; name: vr.iconName; strokeWidth: 2.4; color: vr.muted ? theme.overlay0 : theme.subtext1 }
                    }
                    Text { text: vr.label; color: theme.subtext1; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 72; elide: Text.ElideRight }
                    Bar {
                        id: vbar
                        Layout.fillWidth: true
                        interactive: true
                        value: vr.value
                        fillColor: vr.muted ? theme.overlay0 : theme.text
                        onMoved: v => vr.adjusted(v)
                    }
                    Text {
                        text: Math.round((vbar.dragging ? vbar.dragValue : vr.value) * 100)
                        color: theme.overlay0
                        font.pixelSize: 11
                        Layout.preferredWidth: 24
                        horizontalAlignment: Text.AlignRight
                    }
                }

                VolumeRow {
                    Layout.fillWidth: true
                    visible: page.has && page.s.appVolume >= 0
                    iconName: "app-window"
                    label: page.s.source || "App"
                    value: Math.max(0, page.s.appVolume || 0)
                    onAdjusted: v => page.media.setAppVolume(v)
                }
                VolumeRow {
                    Layout.fillWidth: true
                    visible: page.s.volume >= 0
                    iconName: page.s.muted ? "volume-x" : "volume-2"
                    label: "System"
                    muted: page.s.muted === true
                    value: Math.max(0, page.s.volume || 0)
                    onAdjusted: v => page.media.setVolume(v)
                    onIconClicked: page.media.toggleMute()
                }
            }
        }
    }
}
