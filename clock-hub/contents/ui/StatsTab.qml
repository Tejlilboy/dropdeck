import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import org.kde.plasma.plasma5support as P5Support
import "mocha.js" as Mocha

// System stats from ksystemstats (the same backend as KDE System Monitor),
// plus battery from Plasma's power-management data.
Item {
    id: stats

    // True only while this tab is visible; sensors pause otherwise.
    property bool active: false
    // Wi-Fi interface name (see `ip link`).
    property string wifiInterface: "wlp0s20f3"

    component LiveSensor: Sensors.Sensor {
        enabled: stats.active
        updateRateLimit: 1000
    }

    function num(sensor) {
        const v = Number(sensor.value);
        return isNaN(v) ? 0 : v;
    }
    function temp(sensor) {
        return num(sensor) > 0 ? sensor.formattedValue : "";
    }

    LiveSensor { id: cpu; sensorId: "cpu/all/usage" }
    LiveSensor { id: cpuTemp; sensorId: "cpu/all/averageTemperature" }
    LiveSensor { id: gpu; sensorId: "gpu/gpu0/usage" }
    LiveSensor { id: gpuTemp; sensorId: "gpu/gpu0/temperature" }
    LiveSensor { id: ramPct; sensorId: "memory/physical/usedPercent" }
    LiveSensor { id: ramUsed; sensorId: "memory/physical/used" }
    LiveSensor { id: ramTotal; sensorId: "memory/physical/total" }
    LiveSensor { id: wifiSignal; sensorId: "network/" + stats.wifiInterface + "/signal" }
    LiveSensor { id: wifiName; sensorId: "network/" + stats.wifiInterface + "/network" }
    LiveSensor { id: swapPct; sensorId: "memory/swap/usedPercent" }
    LiveSensor { id: diskPct; sensorId: "disk/all/usedPercent" }
    LiveSensor { id: diskUsed; sensorId: "disk/all/used" }
    LiveSensor { id: diskTotal; sensorId: "disk/all/total" }
    LiveSensor { id: netDown; sensorId: "network/all/download" }
    LiveSensor { id: netUp; sensorId: "network/all/upload" }
    LiveSensor { id: uptime; sensorId: "os/system/uptime" }

    // Battery: { "Has Battery", "Percent", "State" }
    P5Support.DataSource {
        id: power
        engine: "powermanagement"
        connectedSources: stats.active ? ["Battery"] : []
        interval: 5000
        readonly property var battery: data["Battery"] || {}
        readonly property bool charging: battery["State"] === "Charging"
        readonly property string stateText: ({
            "Charging": "Charging",
            "Discharging": "On battery",
            "FullyCharged": "Full",
            "NoCharge": "Plugged in"
        })[battery["State"]] || ""
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        // The big pills
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.largeSpacing

            PillGauge {
                label: "CPU"
                accent: Mocha.accent
                iconName: "cpu-symbolic"
                fraction: stats.num(cpu) / 100
                subText: stats.temp(cpuTemp)
            }
            PillGauge {
                label: "GPU"
                accent: Mocha.green
                iconName: "video-display-symbolic"
                fraction: stats.num(gpu) / 100
                subText: stats.temp(gpuTemp)
            }
            PillGauge {
                label: "RAM"
                accent: Mocha.blue
                iconName: "media-flash-symbolic"
                fraction: stats.num(ramPct) / 100
                subText: ramUsed.formattedValue + " / " + ramTotal.formattedValue
            }
            PillGauge {
                label: "Wi-Fi"
                accent: Mocha.teal
                highIsGood: true
                iconName: "network-wireless-symbolic"
                fraction: stats.num(wifiSignal) / 100
                subText: wifiName.value ? String(wifiName.value) : "Disconnected"
            }
            PillGauge {
                visible: power.battery["Has Battery"] !== false
                label: "Battery"
                accent: Mocha.yellow
                highIsGood: true
                iconName: power.charging ? "battery-full-charging-symbolic" : "battery-full-symbolic"
                fraction: (power.battery["Percent"] || 0) / 100
                subText: power.stateText
            }
        }

        // Secondary stats, two columns, in their own rounded card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: rowsGrid.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: Kirigami.Units.gridUnit * 0.75
            color: Mocha.base
            border.color: Mocha.surface0
            border.width: 1

            GridLayout {
                id: rowsGrid
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                columns: 2
                columnSpacing: Kirigami.Units.gridUnit
                rowSpacing: Kirigami.Units.smallSpacing * 1.5
                uniformCellWidths: true

                StatRow {
                    iconName: "drive-harddisk-symbolic"
                    label: "Swap"
                    accent: Mocha.peach
                    valueText: Math.round(stats.num(swapPct)) + "%"
                    fraction: stats.num(swapPct) / 100
                }
                StatRow {
                    iconName: "drive-harddisk-symbolic"
                    label: "Disk"
                    accent: Mocha.lavender
                    valueText: diskUsed.formattedValue + " / " + diskTotal.formattedValue
                    fraction: stats.num(diskPct) / 100
                }
                StatRow {
                    iconName: "network-wired-symbolic"
                    label: "Network"
                    accent: Mocha.sky
                    valueText: "↓ " + netDown.formattedValue + "  ↑ " + netUp.formattedValue
                }
                StatRow {
                    iconName: "chronometer-symbolic"
                    label: "Uptime"
                    accent: Mocha.pink
                    valueText: uptime.formattedValue
                }
            }
        }
    }
}
