import QtQuick
import QtQuick.Layouts

// Weather beside the clock: icon + temperature, with the conditions and today's high/low under
// it (same two-line rhythm as the clock and date). Shrinks to icon + temperature, or hides, when
// the header is narrow. Click for the next 12 hours. Data: the Weather object in dropdeck.py.
Item {
    id: badge

    required property QtObject weather   // bridge.weather
    property real room: 0                 // width available in the header
    readonly property var now: weather.now
    readonly property bool has: weather.configured && now.temp !== undefined
    readonly property bool full: room >= fullRow.implicitWidth + 8
    readonly property bool popupOpen: popup.visible

    visible: has && room >= compactRow.implicitWidth + 8
    implicitWidth: full ? fullRow.implicitWidth : compactRow.implicitWidth
    implicitHeight: 48

    function close() { popup.visible = false; }

    MouseArea {
        id: hit
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: popup.visible = !popup.visible
        Rectangle {
            anchors.fill: parent
            radius: 10
            color: hit.containsMouse || popup.visible ? theme.surface0 : "transparent"
        }
    }

    // icon + temperature, on the clock's line
    RowLayout {
        id: compactRow
        y: 0
        height: 33
        spacing: 6
        Icon { Layout.alignment: Qt.AlignVCenter; width: 22; height: 22; name: badge.now.icon || "cloud"; color: theme.subtext0; strokeWidth: 2 }
        Text {
            Layout.alignment: Qt.AlignVCenter
            text: (badge.now.temp !== undefined ? badge.now.temp : "–") + "°"
            color: theme.text
            font.pixelSize: 24
            font.bold: true
        }
    }
    // conditions and high/low, on the date's line
    Text {
        id: detail
        visible: badge.full
        y: 33
        height: 15
        verticalAlignment: Text.AlignVCenter
        text: (badge.now.text || "") + (badge.now.high !== undefined && badge.now.high !== null
                                          ? "  ·  " + badge.now.high + "° / " + badge.now.low + "°" : "")
        color: theme.subtext0
        font.pixelSize: 13
        font.bold: true
    }
    Item { id: fullRow; implicitWidth: Math.max(compactRow.implicitWidth, detail.implicitWidth) }

    // ---- next hours ----
    Rectangle {
        id: popup
        visible: false
        z: 100
        x: -4
        y: badge.height + 6
        width: Math.max(260, hoursRow.implicitWidth + 24)
        height: col.implicitHeight + 20
        radius: 12
        color: theme.base
        border.color: theme.surface1

        MouseArea { anchors.fill: parent; onClicked: popup.visible = false } // keeps clicks off the page below

        ColumnLayout {
            id: col
            x: 12; y: 10
            width: popup.width - 24
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                Text { text: badge.weather.place; color: theme.text; font.bold: true; elide: Text.ElideRight; Layout.fillWidth: true }
                Text {
                    text: badge.now.rain !== undefined && badge.now.rain !== null ? badge.now.rain + "% rain today" : ""
                    color: theme.subtext0
                    font.pixelSize: 12
                }
            }
            RowLayout {
                id: hoursRow
                spacing: 14
                Repeater {
                    model: badge.weather.hours
                    delegate: ColumnLayout {
                        required property var modelData
                        spacing: 3
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: appSettings.use24h ? (modelData.hour < 10 ? "0" : "") + modelData.hour + ":00"
                                  : ((modelData.hour % 12) || 12) + (modelData.hour < 12 ? " AM" : " PM")
                            color: theme.subtext0
                            font.pixelSize: 11
                        }
                        Icon { Layout.alignment: Qt.AlignHCenter; width: 18; height: 18; name: modelData.icon; color: theme.subtext0 }
                        Text { Layout.alignment: Qt.AlignHCenter; text: modelData.temp + "°"; color: theme.text; font.bold: true }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: modelData.rain ? modelData.rain + "%" : " "
                            color: theme.overlay0
                            font.pixelSize: 10
                        }
                    }
                }
            }
            Text {
                text: "Open-Meteo · updated " + Qt.formatTime(new Date(badge.weather.updatedAt), appSettings.use24h ? "HH:mm" : "h:mm AP")
                color: theme.overlay0
                font.pixelSize: 10
            }
        }
    }
}
