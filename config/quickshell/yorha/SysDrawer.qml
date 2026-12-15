import QtQuick
import QtQuick.Layouts

// [ SYS // TELEMETRY ] dropdown drawer content.
ColumnLayout {
    id: root
    spacing: Style.s(11)

    YorhaHeader {
        Layout.fillWidth: true
        title: "[ SYS // TELEMETRY ]"
    }

    StatBar {
        Layout.fillWidth: true
        icon: "\uf4bc"
        label: "CPU"
        value: Math.round(TelemetryService.cpuFrac * 100) + "% // " + Math.round(TelemetryService.cpuTemp) + " °C"
        fraction: TelemetryService.cpuFrac
        barColor: TelemetryService.levelColor(Math.max(TelemetryService.cpuFrac, TelemetryService.cpuTemp / 100))
    }

    StatBar {
        Layout.fillWidth: true
        icon: "\uefc5"
        label: "Memory"
        value: TelemetryService.memUsedGb.toFixed(1) + " / " + TelemetryService.memTotalGb.toFixed(1) + " GB"
        fraction: TelemetryService.memFrac
        barColor: TelemetryService.levelColor(TelemetryService.memFrac)
    }

    StatBar {
        visible: TelemetryService.hasGpu
        Layout.fillWidth: true
        icon: "\uf108"
        label: "GPU"
        value: Math.round(TelemetryService.gpuUtil) + "% // " + Math.round(TelemetryService.gpuTemp) + " °C"
        fraction: TelemetryService.gpuUtil / 100
        barColor: TelemetryService.levelColor(Math.max(TelemetryService.gpuUtil / 100, TelemetryService.gpuTemp / 100))
    }

    StatBar {
        visible: TelemetryService.hasBattery
        Layout.fillWidth: true
        icon: TelemetryService.charging ? "\uf0e7" : "\uf240"
        label: "Power"
        value: Math.round(TelemetryService.batPct) + "%"
        detail: TelemetryService.batDetail
        fraction: TelemetryService.batPct / 100
        barColor: TelemetryService.batColor
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Style.s(28)
        color: Style.surfaceItem
        border.width: Style.borderWidth
        border.color: Style.borderSubtle

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.s(10)
            anchors.rightMargin: Style.s(10)
            spacing: Style.s(6)

            Text {
                text: "RX"
                color: Style.green
                font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel }
            }
            Text {
                text: TelemetryService.fmtSpeed(TelemetryService.netDownBps)
                color: Style.fgPrimary
                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "TX"
                color: Style.blue
                font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel }
            }
            Text {
                text: TelemetryService.fmtSpeed(TelemetryService.netUpBps)
                color: Style.fgPrimary
                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
            }
        }
    }
}
