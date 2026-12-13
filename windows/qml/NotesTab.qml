import QtQuick
import QtQuick.Layouts
import "units.js" as Units

// Notes: quick snippets to grab later. Type and press Enter (Shift+Enter for a new line), or
// Paste to keep whatever is on the clipboard, text or a picture (Ctrl+V in the box works too, and
// image files can be dropped on the page). Click a text note to edit it, a picture to open it;
// copy or delete with the buttons on the right. Data: the Notes object in dropdeck.py.
Item {
    id: page

    required property QtObject notes   // bridge.notes
    property int cardRadius: Math.round(Units.gridUnit * 0.75)
    property string copiedId: ""
    property string editingId: ""

    Timer { id: copiedReset; interval: 1400; onTriggered: page.copiedId = "" }

    function ago(ms) {
        const s = Math.max(0, (Date.now() - ms) / 1000);
        if (s < 60) return "just now";
        if (s < 3600) return Math.floor(s / 60) + " min ago";
        if (s < 86400) return Math.floor(s / 3600) + " h ago";
        if (s < 7 * 86400) return Math.floor(s / 86400) + " d ago";
        return Qt.formatDate(new Date(ms), "MMM d");
    }
    function addTyped() {
        if (composer.text.trim() === "") return;
        notes.add(composer.text);
        composer.text = "";
    }

    component IconButton: MouseArea {
        id: ib
        property string iconName
        property string tip
        implicitWidth: 26
        implicitHeight: 26
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: ib.pressed ? theme.surface1 : ib.containsMouse ? theme.surface0 : "transparent"
        }
        Icon {
            anchors.centerIn: parent
            width: 14; height: 14
            name: ib.iconName
            strokeWidth: 2.4
            color: ib.containsMouse ? theme.text : theme.subtext0
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Units.largeSpacing

        // ── New note ──────────────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.min(110, Math.max(44, composer.implicitHeight + 20))
            radius: page.cardRadius
            color: theme.base
            border.color: composer.activeFocus ? theme.overlay0 : theme.surface0

            RowLayout {
                anchors.fill: parent
                anchors.margins: 8
                anchors.leftMargin: 12
                spacing: 6

                Flickable {
                    id: composeFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: composer.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: composer
                        width: composeFlick.width
                        y: Math.max(0, (composeFlick.height - implicitHeight) / 2)
                        wrapMode: TextEdit.Wrap
                        color: theme.text
                        selectionColor: theme.surface2
                        selectedTextColor: theme.text
                        Keys.onPressed: event => {
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                page.addTyped();
                                event.accepted = true;
                            } else if (event.matches(StandardKey.Paste) && page.notes.pasteImage() !== "") {
                                event.accepted = true; // a picture became a note; text pastes into the box as usual
                            }
                        }
                        Text {
                            visible: composer.text.length === 0
                            text: "Type a note and press Enter, or paste text or a picture…"
                            color: theme.overlay0
                        }
                    }
                }
                Chip {
                    text: "Paste"
                    onClicked: page.notes.addFromClipboard()
                }
                Chip {
                    text: "Add"
                    selected: composer.text.trim() !== ""
                    onClicked: page.addTyped()
                }
            }
        }

        // ── Saved notes ───────────────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                visible: page.notes.items.length === 0
                spacing: 6
                Icon { Layout.alignment: Qt.AlignHCenter; name: "sticky-note"; color: theme.overlay0; width: 26; height: 26 }
                Text { Layout.alignment: Qt.AlignHCenter; text: "No notes yet"; color: theme.text; font.bold: true }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Copy text or a picture, then press Paste to keep it here for later."
                    color: theme.subtext0
                    font.pixelSize: 12
                }
            }

            ListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds
                model: page.notes.items
                delegate: Rectangle {
                    id: card
                    required property var modelData
                    readonly property bool editing: page.editingId === modelData.id
                    readonly property bool isImage: !!modelData.image
                    width: list.width
                    height: body.implicitHeight + 20
                    radius: page.cardRadius
                    color: theme.base
                    border.color: editing ? theme.overlay0 : hover.containsMouse ? theme.surface1 : theme.surface0

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: card.isImage ? Qt.PointingHandCursor : Qt.IBeamCursor
                        onClicked: {
                            if (card.isImage) { page.notes.openImage(card.modelData.id); return; }
                            page.editingId = card.modelData.id;
                            editor.text = card.modelData.text;
                            editor.forceActiveFocus();
                            editor.cursorPosition = editor.text.length;
                        }
                    }

                    RowLayout {
                        id: body
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 10
                        anchors.leftMargin: 12
                        spacing: 6

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Image {
                                visible: card.isImage
                                readonly property real fit: Math.min(1, 150 / Math.max(1, card.modelData.h || 1),
                                                                     (list.width - 90) / Math.max(1, card.modelData.w || 1))
                                Layout.preferredWidth: Math.round((card.modelData.w || 0) * fit)
                                Layout.preferredHeight: Math.round((card.modelData.h || 0) * fit)
                                source: card.isImage ? card.modelData.imageUrl : ""
                                sourceSize.height: 300 // decode small: the file stays full size
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                smooth: true
                                mipmap: true
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: !card.editing && !card.isImage
                                text: card.modelData.text
                                color: theme.text
                                wrapMode: Text.Wrap
                                maximumLineCount: 6
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                            TextEdit {
                                id: editor
                                Layout.fillWidth: true
                                visible: card.editing
                                wrapMode: TextEdit.Wrap
                                color: theme.text
                                selectionColor: theme.surface2
                                selectedTextColor: theme.text
                                function finish() {
                                    if (!card.editing) return;
                                    if (text.trim() === "") page.notes.remove(card.modelData.id);
                                    else page.notes.update(card.modelData.id, text);
                                    page.editingId = "";
                                }
                                onActiveFocusChanged: if (!activeFocus) finish()
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Escape
                                        || ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier))) {
                                        finish();
                                        event.accepted = true;
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true // keeps the column full width for picture notes too
                                elide: Text.ElideRight
                                text: card.editing ? "Enter to save · Shift+Enter for a new line"
                                      : card.isImage ? "Picture · " + card.modelData.w + "×" + card.modelData.h + " · " + page.ago(card.modelData.updated)
                                      : page.ago(card.modelData.updated)
                                color: theme.overlay0
                                font.pixelSize: 11
                            }
                        }
                        IconButton {
                            Layout.alignment: Qt.AlignTop
                            iconName: page.copiedId === card.modelData.id ? "check" : "copy"
                            onClicked: {
                                if (card.isImage) page.notes.copyImage(card.modelData.id);
                                else page.notes.copy(card.modelData.text);
                                page.copiedId = card.modelData.id;
                                copiedReset.restart();
                            }
                        }
                        IconButton {
                            Layout.alignment: Qt.AlignTop
                            iconName: "trash"
                            onClicked: page.notes.remove(card.modelData.id)
                        }
                    }
                }
            }
        }
    }

    // Image files dragged in from Explorer.
    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: d => { if (d.hasUrls) page.notes.addFiles(d.urls); }
    }
    Rectangle {
        anchors.fill: parent
        visible: drop.containsDrag
        radius: page.cardRadius
        color: Qt.alpha(theme.base, 0.92)
        border.color: theme.overlay0
        border.width: 1.5
        Text { anchors.centerIn: parent; text: "Drop pictures to keep them as notes"; color: theme.text; font.bold: true }
    }
}
