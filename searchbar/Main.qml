import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.milou as Milou
import "mocha.js" as Mocha

// Search sheet grounded on the bottom edge of the screen. Its lower corners flare outward
// into the screen edge like a water meniscus; results stack upward above the field.
// Search results come from KRunner (apps, files, settings, calculator, …).
Window {
    id: win

    required property QtObject bridge

    readonly property int barWidth: 680   // width of the sheet body (without flares)
    readonly property int flare: 28       // size of the meniscus curve at each bottom corner
    readonly property int pad: 14         // inner padding of the sheet
    readonly property int fieldHeight: 52
    // Concentric with the search pill: pill radius + padding, so the outer curve follows the inner one.
    readonly property int topRadius: fieldHeight / 2 + pad
    readonly property int rowHeight: 52
    readonly property int maxRows: 7
    property bool wasActive: false

    width: barWidth + flare * 2
    height: content.implicitHeight + pad * 2
    color: "transparent"
    visible: false
    title: "Search"

    LayerShell.Window.scope: "searchbar"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorBottom
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
    LayerShell.Window.exclusionZone: -1

    function open(text) {
        field.text = text || "";
        list.currentIndex = 0;
        show();
        requestActivate();
        field.forceActiveFocus();
        reveal.restart();
    }
    function close() {
        wasActive = false;
        hide();
        field.text = "";
    }
    function toggle() {
        visible ? close() : open("");
    }
    function runIndex(i) {
        if (i < 0 || i >= list.count) {
            return;
        }
        results.run(results.index(i, 0));
        close();
    }

    Connections {
        target: win.bridge
        function onToggleRequested() { win.toggle(); }
        function onQueryRequested(text) { win.open(text); }
    }

    // Close when focus moves elsewhere (e.g. clicking another window).
    onActiveChanged: {
        if (active) {
            wasActive = true;
        } else if (wasActive && visible) {
            close();
        }
    }

    Milou.ResultsModel {
        id: results
        limit: 20
        queryString: field.text
        onQueryStringChanged: list.currentIndex = 0
    }

    // Everything slides up out of the screen edge on open.
    Item {
        id: sheet
        width: win.width
        height: win.height
        transform: Translate { id: slide; y: 0 }

        ParallelAnimation {
            id: reveal
            NumberAnimation { target: slide; property: "y"; from: win.height; to: 0; duration: 260; easing.type: Easing.OutCubic }
            NumberAnimation { target: sheet; property: "opacity"; from: 0.4; to: 1; duration: 200 }
        }

        // ── The grounded meniscus shape ─────────────────────────────────────
        Shape {
            id: shape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            readonly property real w: width
            readonly property real h: height
            readonly property real f: win.flare
            readonly property real r: win.topRadius

            // Fill (closed along the screen edge)
            ShapePath {
                fillColor: Mocha.base
                strokeColor: "transparent"
                startX: 0; startY: shape.h
                PathCubic { // left meniscus: tangent to the screen edge, then rising into the wall
                    x: shape.f; y: shape.h - shape.f
                    control1X: shape.f * 0.6; control1Y: shape.h
                    control2X: shape.f; control2Y: shape.h - shape.f * 0.4
                }
                PathLine { x: shape.f; y: shape.r }
                PathArc { x: shape.f + shape.r; y: 0; radiusX: shape.r; radiusY: shape.r }
                PathLine { x: shape.w - shape.f - shape.r; y: 0 }
                PathArc { x: shape.w - shape.f; y: shape.r; radiusX: shape.r; radiusY: shape.r }
                PathLine { x: shape.w - shape.f; y: shape.h - shape.f }
                PathCubic { // right meniscus
                    x: shape.w; y: shape.h
                    control1X: shape.w - shape.f; control1Y: shape.h - shape.f * 0.4
                    control2X: shape.w - shape.f * 0.6; control2Y: shape.h
                }
                PathLine { x: 0; y: shape.h }
            }

            // Outline (open at the bottom so it melts into the screen edge)
            ShapePath {
                fillColor: "transparent"
                strokeColor: Mocha.surface1
                strokeWidth: 1.5
                startX: 0; startY: shape.h - 0.75
                PathCubic {
                    x: shape.f; y: shape.h - shape.f
                    control1X: shape.f * 0.6; control1Y: shape.h - 0.75
                    control2X: shape.f; control2Y: shape.h - shape.f * 0.4
                }
                PathLine { x: shape.f; y: shape.r }
                PathArc { x: shape.f + shape.r; y: 0.75; radiusX: shape.r; radiusY: shape.r }
                PathLine { x: shape.w - shape.f - shape.r; y: 0.75 }
                PathArc { x: shape.w - shape.f; y: shape.r; radiusX: shape.r; radiusY: shape.r }
                PathLine { x: shape.w - shape.f; y: shape.h - shape.f }
                PathCubic {
                    x: shape.w; y: shape.h - 0.75
                    control1X: shape.w - shape.f; control1Y: shape.h - shape.f * 0.4
                    control2X: shape.w - shape.f * 0.6; control2Y: shape.h - 0.75
                }
            }
        }

        ColumnLayout {
            id: content
            x: win.flare + win.pad
            y: win.pad
            width: win.barWidth - win.pad * 2
            spacing: 10

            // ── Results ──────────────────────────────────────────────────────
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? Math.min(contentHeight, win.rowHeight * win.maxRows + 60) : 0
                visible: field.text.length > 0 && count > 0
                clip: true
                model: results
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 120
                highlightResizeDuration: 0
                keyNavigationWraps: true

                section.property: "category"
                section.delegate: Text {
                    required property string section
                    width: ListView.view.width
                    height: 26
                    leftPadding: 12
                    verticalAlignment: Text.AlignBottom
                    bottomPadding: 4
                    text: section.toUpperCase()
                    color: Mocha.overlay0
                    font.family: Kirigami.Theme.defaultFont.family
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1
                }

                highlight: Rectangle {
                    radius: 14
                    color: Mocha.surface0
                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: parent.height * 0.5
                        radius: 2
                        color: Mocha.accent
                    }
                }

                delegate: MouseArea {
                    id: row
                    required property int index
                    required property var model
                    readonly property bool current: ListView.isCurrentItem

                    width: ListView.view.width
                    height: win.rowHeight
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: list.currentIndex = index
                    onClicked: win.runIndex(index)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        spacing: 12

                        Kirigami.Icon {
                            source: row.model.decoration
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: row.model.display || ""
                                color: row.current ? Mocha.text : Mocha.subtext1
                                font.family: Kirigami.Theme.defaultFont.family
                                font.pixelSize: 14
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: row.model.subtext || ""
                                color: Mocha.overlay0
                                font.family: Kirigami.Theme.defaultFont.family
                                font.pixelSize: 12
                                elide: Text.ElideMiddle
                            }
                        }
                        Rectangle {
                            visible: row.current
                            implicitWidth: enterHint.implicitWidth + 14
                            implicitHeight: 22
                            radius: 11
                            color: Mocha.crust
                            Text {
                                id: enterHint
                                anchors.centerIn: parent
                                text: "↵"
                                color: Mocha.accent
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }
                    }
                }
            }

            // Divider between results and field
            Rectangle {
                visible: list.visible
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                implicitHeight: 1
                color: Mocha.surface0
            }

            // ── Search field ────────────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: win.fieldHeight
                radius: height / 2
                color: Mocha.mantle
                border.color: field.activeFocus ? Mocha.accent : Mocha.surface0
                border.width: 1.5

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 12
                    spacing: 12

                    Kirigami.Icon {
                        source: "search-symbolic"
                        isMask: true
                        color: Mocha.accent
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                    }

                    TextInput {
                        id: field
                        Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Mocha.text
                        selectionColor: Mocha.accent
                        selectedTextColor: Mocha.crust
                        selectByMouse: true
                        clip: true
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pixelSize: 17

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: field.text.length === 0
                            text: "Search apps, files, settings…"
                            color: Mocha.overlay0
                            font: field.font
                        }

                        Keys.onPressed: event => {
                            switch (event.key) {
                            case Qt.Key_Escape:
                                win.close();
                                break;
                            case Qt.Key_Down:
                            case Qt.Key_Tab:
                                list.incrementCurrentIndex();
                                break;
                            case Qt.Key_Up:
                            case Qt.Key_Backtab:
                                list.decrementCurrentIndex();
                                break;
                            case Qt.Key_Return:
                            case Qt.Key_Enter:
                                win.runIndex(list.currentIndex);
                                break;
                            default:
                                return;
                            }
                            event.accepted = true;
                        }
                    }

                    // Busy dot while KRunner is still searching
                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: Mocha.accent
                        visible: results.querying
                        SequentialAnimation on opacity {
                            running: results.querying
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.2; duration: 400 }
                            NumberAnimation { to: 1; duration: 400 }
                        }
                    }

                    Rectangle {
                        implicitWidth: escText.implicitWidth + 16
                        implicitHeight: 24
                        radius: 12
                        color: Mocha.crust
                        border.color: Mocha.surface0
                        Text {
                            id: escText
                            anchors.centerIn: parent
                            text: "esc"
                            color: Mocha.overlay0
                            font.family: Kirigami.Theme.defaultFont.family
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }
                }
            }
        }
    }
}
