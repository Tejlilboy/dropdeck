import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Shapes
import QtCore
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import "../clock-hub/contents/ui"
import "../clock-hub/contents/ui/mocha.js" as Mocha

// Clock sheet grounded on the TOP edge of the screen: its upper corners flare into the edge
// like a water meniscus, its lower corners are concentric with the cards inside.
// Content (CalendarTab, StatsTab, TabSwitcher) is shared with the Clock Hub plasmoid.
// Opened by clicking the Clock Hub pill in the panel.
Window {
    id: win

    required property QtObject bridge

    readonly property int bodyWidth: 610
    readonly property int bodyHeight: 405  // was 540; cut by a quarter
    readonly property int flare: 28
    readonly property int pad: 16
    readonly property int cardRadius: Math.round(Kirigami.Units.gridUnit * 0.75) // matches the inner cards
    readonly property int bottomRadius: cardRadius + pad                        // concentric with them
    property bool wasActive: false

    width: bodyWidth + flare * 2
    height: bodyHeight
    color: "transparent"
    visible: false
    title: "Clock"

    LayerShell.Window.scope: "clocksheet"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
    LayerShell.Window.exclusionZone: -1

    // Stand-in for the plasmoid's root item, which CalendarTab expects.
    QtObject {
        id: clockHub
        property date now: new Date()
        property date today: new Date()
        property bool expanded: win.visible
    }
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            clockHub.now = new Date();
            if (clockHub.now.toDateString() !== clockHub.today.toDateString()) {
                clockHub.today = clockHub.now;
            }
        }
    }

    Settings {
        id: settings
        category: "ClockSheet"
        property int lastTab: 0
    }

    function open() {
        clockHub.now = new Date();
        show();
        requestActivate();
        sheet.forceActiveFocus();
        reveal.restart();
    }
    function close() {
        wasActive = false;
        hide();
    }
    function cycle(step) {
        tabs.currentIndex = (tabs.currentIndex + step + tabs.count) % tabs.count;
    }

    Connections {
        target: win.bridge
        function onToggleClockRequested() { win.visible ? win.close() : win.open(); }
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
        transform: Translate { id: slide; y: 0 }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) win.close();
            else if (event.key === Qt.Key_Right || (event.key === Qt.Key_Tab && event.modifiers & Qt.ControlModifier)) win.cycle(1);
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) win.cycle(-1);
            else return;
            event.accepted = true;
        }

        ParallelAnimation {
            id: reveal
            NumberAnimation { target: slide; property: "y"; from: -win.height; to: 0; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: sheet; property: "opacity"; from: 0.4; to: 1; duration: 200 }
        }

        // ── The grounded meniscus shape (mirror of the search bar) ──────────
        Shape {
            id: shape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            readonly property real w: width
            readonly property real h: height
            readonly property real f: win.flare
            readonly property real r: win.bottomRadius

            ShapePath {
                fillColor: Mocha.mantle
                strokeColor: "transparent"
                startX: 0; startY: 0
                PathCubic { // left meniscus into the top edge
                    x: shape.f; y: shape.f
                    control1X: shape.f * 0.6; control1Y: 0
                    control2X: shape.f; control2Y: shape.f * 0.4
                }
                PathLine { x: shape.f; y: shape.h - shape.r }
                PathArc { x: shape.f + shape.r; y: shape.h; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
                PathLine { x: shape.w - shape.f - shape.r; y: shape.h }
                PathArc { x: shape.w - shape.f; y: shape.h - shape.r; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
                PathLine { x: shape.w - shape.f; y: shape.f }
                PathCubic { // right meniscus
                    x: shape.w; y: 0
                    control1X: shape.w - shape.f; control1Y: shape.f * 0.4
                    control2X: shape.w - shape.f * 0.6; control2Y: 0
                }
                PathLine { x: 0; y: 0 }
            }

            // Outline, open along the top so it melts into the screen edge
            ShapePath {
                fillColor: "transparent"
                strokeColor: Mocha.surface1
                strokeWidth: 1.5
                startX: 0; startY: 0.75
                PathCubic {
                    x: shape.f; y: shape.f
                    control1X: shape.f * 0.6; control1Y: 0.75
                    control2X: shape.f; control2Y: shape.f * 0.4
                }
                PathLine { x: shape.f; y: shape.h - shape.r }
                PathArc { x: shape.f + shape.r; y: shape.h - 0.75; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
                PathLine { x: shape.w - shape.f - shape.r; y: shape.h - 0.75 }
                PathArc { x: shape.w - shape.f; y: shape.h - shape.r; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
                PathLine { x: shape.w - shape.f; y: shape.f }
                PathCubic {
                    x: shape.w; y: 0.75
                    control1X: shape.w - shape.f; control1Y: shape.f * 0.4
                    control2X: shape.w - shape.f * 0.6; control2Y: 0.75
                }
            }
        }

        ColumnLayout {
            x: win.flare + win.pad
            y: win.pad
            width: win.bodyWidth - win.pad * 2
            height: win.bodyHeight - win.pad * 2
            spacing: Kirigami.Units.largeSpacing

            // Header: the sheet covers the panel clock, so it shows the time itself.
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                ColumnLayout {
                    spacing: 0
                    Text {
                        text: Qt.formatTime(clockHub.now, Qt.locale().timeFormat(Locale.ShortFormat))
                        color: Mocha.text
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pixelSize: 28
                        font.bold: true
                    }
                    Text {
                        text: Qt.formatDate(clockHub.today, "dddd, MMMM d")
                        color: Mocha.accent
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pixelSize: 13
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }

                TabSwitcher {
                    id: tabs
                    tabs: [
                        { text: "Calendar", icon: "view-calendar-symbolic" },
                        { text: "System", icon: "speedometer-symbolic" },
                        { text: "GitHub", icon: "vcs-branch-symbolic" }
                    ]
                    Component.onCompleted: {
                        const saved = settings.lastTab;
                        currentIndex = (saved >= 0 && saved < count) ? saved : 0;
                    }
                    onCurrentIndexChanged: settings.lastTab = currentIndex
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: tabs.currentIndex

                CalendarTab {
                    hub: clockHub
                    sideEvents: true
                }
                StatsTab {
                    active: win.visible && tabs.currentIndex === 1
                }
                GitHubTab {
                    github: win.bridge.github
                    active: win.visible && tabs.currentIndex === 2
                    cardRadius: win.cardRadius
                }
            }
        }
    }
}
