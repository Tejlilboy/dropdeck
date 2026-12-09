import QtQuick
import QtQuick.Layouts
import "mocha.js" as Mocha
import "units.js" as Units

// System stats sampled by the Stats object in clocksheet.py (psutil + performance counters).
// Wi-Fi and Battery pills only appear on machines that have them.
Item {
    id: stats

    required property QtObject source // bridge.stats
    property bool active: false       // sampling runs only while the tab is visible
    readonly property var d: source.data

    onActiveChanged: source.setActive(active)

    function num(v) { return typeof v === "number" && !isNaN(v) ? v : 0; }

    ColumnLayout {
        anchors.fill: parent
        spacing: Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Units.largeSpacing

            PillGauge {
                label: "CPU"
                accent: theme.accent
                iconName: "cpu"
                fraction: stats.num(stats.d.cpu) / 100
            }
            PillGauge {
                label: "GPU"
                accent: Mocha.green
                iconName: "monitor"
                fraction: stats.num(stats.d.gpu) / 100
                subText: stats.d.gpuName || ""
            }
            PillGauge {
                label: "VRAM"
                accent: Mocha.sapphire
                iconName: "layers"
                fraction: stats.num(stats.d.vramFraction)
                subText: stats.d.vramText || ""
            }
            PillGauge {
                label: "RAM"
                accent: Mocha.blue
                iconName: "memory"
                fraction: stats.num(stats.d.ram) / 100
                subText: stats.d.ramText || ""
            }
            PillGauge {
                visible: stats.d.hasWifi === true
                label: "Wi-Fi"
                accent: Mocha.teal
                highIsGood: true
                iconName: "wifi"
                fraction: stats.num(stats.d.wifi) / 100
                subText: stats.d.wifiName || ""
            }
            PillGauge {
                visible: stats.d.hasBattery === true
                label: "Battery"
                accent: Mocha.yellow
                highIsGood: true
                iconName: stats.d.charging ? "battery-charging" : "battery"
                fraction: stats.num(stats.d.battery) / 100
                subText: stats.d.batteryText || ""
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: rowsGrid.implicitHeight + Units.largeSpacing * 2
            radius: Units.gridUnit * 0.75
            color: theme.base
            border.color: theme.surface0
            border.width: 1

            GridLayout {
                id: rowsGrid
                anchors.fill: parent
                anchors.margins: Units.largeSpacing
                columns: 2
                columnSpacing: Units.gridUnit
                rowSpacing: Units.smallSpacing * 1.5
                uniformCellWidths: true

                StatRow {
                    iconName: "hard-drive"
                    label: "Swap"
                    accent: Mocha.peach
                    valueText: Math.round(stats.num(stats.d.swap)) + "%"
                    fraction: stats.num(stats.d.swap) / 100
                }
                StatRow {
                    iconName: "hard-drive"
                    label: "Disk"
                    accent: Mocha.lavender
                    valueText: stats.d.diskText || ""
                    fraction: stats.num(stats.d.diskFraction)
                }
                StatRow {
                    iconName: "network"
                    label: "Network"
                    accent: Mocha.sky
                    valueText: stats.d.netText || ""
                }
                StatRow {
                    iconName: "timer"
                    label: "Uptime"
                    accent: Mocha.pink
                    valueText: stats.d.uptime || ""
                }
            }
        }
    }
}
