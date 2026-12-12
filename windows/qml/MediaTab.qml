import QtQuick
import QtQuick.Layouts
import "units.js" as Units

// Media page: whatever Windows' media controls see (YouTube / YouTube Music in a browser,
// Spotify, ...): cover, title, progress with seeking, play/pause and skips, and volume for the
// playing app and the whole system. Data: the Media object in dropdeck.py.
Item {
    id: page

    required property QtObject media   // bridge.media
    property int cardRadius: Math.round(Units.gridUnit * 0.75)
    readonly property var s: media.state
    readonly property bool has: s.hasSession === true

    // Position between updates: the app reports position + when, and we count forward while playing.
    property double now: Date.now()
    Timer { interval: 500; repeat: true; running: page.visible && page.s.playing === true; onTriggered: page.now = Date.now() }
    readonly property real duration: s.duration || 0
    readonly property real position: {
        let p = s.position || 0;
        if (s.playing && s.updatedAt > 0) p += Math.max(0, now - s.updatedAt) / 1000 * (s.rate || 1);
        return duration > 0 ? Math.min(p, duration) : p;
    }
    // After a seek, show where we asked for until the app reports back.
    property real pendingSeek: -1
    Timer { id: seekHold; interval: 1500; onTriggered: page.pendingSeek = -1 }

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

            ColumnLayout {
                anchors.centerIn: parent
                visible: !page.has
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
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 14
                visible: page.has

                CoverImage {
                    id: cover
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: aspect > 1.3 ? 200 : Math.min(176, parent.height)
                    Layout.preferredHeight: aspect > 1.3 ? Math.round(200 / aspect) : Layout.preferredWidth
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
                    }

                    Item { Layout.fillHeight: true }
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
                        visible: text !== "" && text !== page.s.title
                        text: page.s.album || ""
                        color: theme.overlay0
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Item { Layout.fillHeight: true }

                    // Progress (seekable when the app allows it)
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: page.duration > 0
                        spacing: 0
                        Bar {
                            Layout.fillWidth: true
                            interactive: page.s.canSeek === true
                            value: page.duration > 0 ? (page.pendingSeek >= 0 ? page.pendingSeek : page.position) / page.duration : 0
                            onReleased: v => {
                                page.pendingSeek = v * page.duration;
                                seekHold.restart();
                                page.media.seek(page.pendingSeek);
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: page.clock(page.pendingSeek >= 0 ? page.pendingSeek : page.position); color: theme.overlay0; font.pixelSize: 11 }
                            Item { Layout.fillWidth: true }
                            Text { text: page.clock(page.duration); color: theme.overlay0; font.pixelSize: 11 }
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 10
                        RoundButton { iconName: "skip-back"; enabled: page.s.canPrev === true; onClicked: page.media.previous() }
                        RoundButton {
                            size: 44
                            primary: true
                            iconName: page.s.playing ? "pause" : "play"
                            enabled: page.s.canPlayPause !== false
                            onClicked: page.media.playPause()
                        }
                        RoundButton { iconName: "skip-forward"; enabled: page.s.canNext === true; onClicked: page.media.next() }
                    }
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
