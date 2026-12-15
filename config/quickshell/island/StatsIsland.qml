import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower

// Top-left island: RAM, CPU usage & temperature, GPU, network throughput, battery.
PanelWindow {
    id: win
    required property var modelData
    screen: modelData

    anchors { top: true; left: true }
    margins.left: Style.s(12)
    implicitWidth: Style.s(400)
    implicitHeight: Style.s(420)
    exclusiveZone: -1                     // -1 = ignore the main island's reserved strip so we start at the screen top too
    color: "transparent"
    WlrLayershell.namespace: "dynamic-island-stats"
    WlrLayershell.layer: WlrLayer.Top

    mask: Region { item: island }

    // ───────────────────────── data ─────────────────────────

    property real memTotalKb: 0
    property real memAvailKb: 0
    property real cpuTemp: 0
    property real cpuFrac: 0
    property real prevCpuTotal: 0
    property real prevCpuIdle: 0

    property bool hasGpu: false
    property real gpuUtil: 0
    property real gpuTemp: 0

    property real netDownBps: 0
    property real netUpBps: 0
    property real prevNetRx: -1
    property real prevNetTx: -1
    property double prevNetMs: 0

    readonly property real memUsedGb: (memTotalKb - memAvailKb) / 1048576
    readonly property real memTotalGb: memTotalKb / 1048576
    readonly property real memFrac: memTotalKb > 0 ? (memTotalKb - memAvailKb) / memTotalKb : 0

    // Single lightweight poll for RAM, CPU usage (/proc/stat), CPU temp (hwmon), and net bytes (/proc/net/dev)
    Process {
        id: poll
        command: ["sh", "-c",
            "t=0; for h in /sys/class/hwmon/hwmon*; do " +
            "if [ \"$(cat $h/name 2>/dev/null)\" = coretemp ]; then t=$(cat $h/temp1_input 2>/dev/null || echo 0); break; fi; done; " +
            "[ \"$t\" = 0 ] && for h in /sys/class/hwmon/hwmon*; do " +
            "case \"$(cat $h/name 2>/dev/null)\" in k10temp|zenpower) t=$(cat $h/temp1_input 2>/dev/null || echo 0); break;; esac; done; " +
            "cpu=$(awk '/^cpu /{tot=0; for(i=2;i<=NF;i++) tot+=$i; idle=$5+$6; print tot, idle; exit}' /proc/stat); " +
            "mem=$(awk '/MemTotal/{a=$2} /MemAvailable/{b=$2} END{print a, b}' /proc/meminfo); " +
            "net=$(awk 'NR>2 && $1 !~ /^lo:/ {rx+=$2; tx+=$10} END{printf \"%.0f %.0f\", rx, tx}' /proc/net/dev); " +
            "echo \"$mem $t $cpu $net\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(/\s+/).map(Number)
                if (p.length < 7) return
                win.memTotalKb = p[0]
                win.memAvailKb = p[1]
                win.cpuTemp = p[2] / 1000

                const tot = p[3]
                const idle = p[4]
                if (win.prevCpuTotal > 0 && tot > win.prevCpuTotal) {
                    const dTot = tot - win.prevCpuTotal
                    const dIdle = idle - win.prevCpuIdle
                    win.cpuFrac = Math.max(0, Math.min(1, (dTot - dIdle) / dTot))
                }
                win.prevCpuTotal = tot
                win.prevCpuIdle = idle

                const rx = p[5]
                const tx = p[6]
                const nowMs = Date.now()
                if (win.prevNetRx >= 0 && nowMs > win.prevNetMs) {
                    const dt = (nowMs - win.prevNetMs) / 1000
                    win.netDownBps = Math.max(0, (rx - win.prevNetRx) / dt)
                    win.netUpBps = Math.max(0, (tx - win.prevNetTx) / dt)
                }
                win.prevNetRx = rx
                win.prevNetTx = tx
                win.prevNetMs = nowMs
            }
        }
    }

    // GPU telemetry polled only while expanded so a runtime-suspended dGPU stays asleep on battery
    Process {
        id: gpuPoll
        command: ["sh", "-c",
            "if command -v nvidia-smi >/dev/null 2>&1; then " +
            "  out=$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -1); " +
            "  if [ -n \"$out\" ]; then echo \"$out\" | tr ',' ' '; exit 0; fi; " +
            "fi; " +
            "for h in /sys/class/hwmon/hwmon*; do " +
            "  case \"$(cat $h/name 2>/dev/null)\" in amdgpu|nouveau) " +
            "    t=$(cat $h/temp1_input 2>/dev/null || echo 0); " +
            "    u=$(cat $h/device/gpu_busy_percent 2>/dev/null || echo 0); " +
            "    echo \"$u $((t / 1000))\"; exit 0;; " +
            "  esac; " +
            "done; echo \"NONE\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim()
                if (!s || s === "NONE") {
                    win.hasGpu = false
                    return
                }
                const parts = s.split(/\s+/).map(Number)
                if (parts.length >= 2 && !isNaN(parts[0]) && !isNaN(parts[1])) {
                    win.hasGpu = true
                    win.gpuUtil = Math.max(0, Math.min(100, parts[0]))
                    win.gpuTemp = Math.max(0, parts[1])
                }
            }
        }
    }

    Timer {
        interval: 2000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: {
            if (!poll.running) poll.running = true
            if (win.expanded && !gpuPoll.running) gpuPoll.running = true
        }
    }

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery?.isLaptopBattery ?? false
    readonly property real batPct: {
        const p = battery?.percentage ?? 0
        return p <= 1 ? p * 100 : p
    }
    readonly property bool charging: battery?.state === UPowerDeviceState.Charging
    readonly property bool full: battery?.state === UPowerDeviceState.FullyCharged
    readonly property real watts: Math.abs(battery?.changeRate ?? 0)

    function levelColor(frac) {      // for RAM, CPU, GPU, and temperature
        return frac < 0.7 ? Style.green : frac < 0.85 ? Style.orange : Style.red
    }
    readonly property color batColor:
        (charging || full) ? Style.green : batPct <= 20 ? Style.red : batPct <= 40 ? Style.orange : Style.text

    function fmtTime(sec) {
        if (!sec || sec <= 0) return ""
        const h = Math.floor(sec / 3600), m = Math.round((sec % 3600) / 60)
        return h > 0 ? h + "h " + m + "m" : m + "m"
    }
    function fmtSpeed(bps) {
        if (bps >= 1048576) return (bps / 1048576).toFixed(1) + " MB/s"
        if (bps >= 1024) return Math.round(bps / 1024) + " KB/s"
        return Math.round(bps) + " B/s"
    }
    readonly property string batDetail: {
        if (full) return "Fully charged"
        const w = watts.toFixed(1) + " W"
        const t = charging ? fmtTime(battery?.timeToFull) : fmtTime(battery?.timeToEmpty)
        if (t === "") return w + (charging ? " charging" : " draw")
        return w + (charging ? "  ·  " + t + " until full" : "  ·  " + t + " left")
    }

    // ───────────────────────── state ─────────────────────────

    property bool expanded: false
    Timer {
        id: expandTimer; interval: 180
        onTriggered: {
            win.expanded = true
            if (!gpuPoll.running) gpuPoll.running = true
        }
    }
    Timer { id: collapseTimer; interval: 350; onTriggered: win.expanded = false }

    // ───────────────────────── the island ─────────────────────────

    readonly property int expandedH: expandedCol.implicitHeight + Style.s(36)

    Rectangle {
        id: island
        x: 0
        y: Style.gap
        width: win.expanded ? Style.s(340) : Style.s(236)
        height: win.expanded ? Math.max(Style.s(180), win.expandedH) : Style.compactH
        radius: Math.min(height / 2, Style.s(32))
        color: Style.bg
        clip: true

        Behavior on width  { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        HoverHandler {
            onHoveredChanged: {
                if (hovered) { collapseTimer.stop(); expandTimer.restart() }
                else { expandTimer.stop(); collapseTimer.restart() }
            }
        }

        // ── idle ──
        View {
            active: !win.expanded
            width: Style.s(236) - Style.s(20)
            height: Style.compactH

            Row {
                anchors.fill: parent
                spacing: 0

                // CPU %
                Item {
                    width: win.hasBattery ? parent.width * 0.27 : parent.width / 3
                    height: parent.height
                    Row {
                        anchors.centerIn: parent
                        spacing: Style.s(5)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\uf4bc"
                            color: Style.dim
                            font { family: Style.iconFont; pixelSize: Style.s(11) }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(win.cpuFrac * 100) + "%"
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(12); weight: Font.DemiBold }
                        }
                    }
                }
                // RAM %
                Item {
                    width: win.hasBattery ? parent.width * 0.27 : parent.width / 3
                    height: parent.height
                    Row {
                        anchors.centerIn: parent
                        spacing: Style.s(5)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\uefc5"
                            color: Style.dim
                            font { family: Style.iconFont; pixelSize: Style.s(11) }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(win.memFrac * 100) + "%"
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(12); weight: Font.DemiBold }
                        }
                    }
                }
                // CPU Temp
                Item {
                    width: win.hasBattery ? parent.width * 0.24 : parent.width / 3
                    height: parent.height
                    Row {
                        anchors.centerIn: parent
                        spacing: Style.s(5)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\uf2c9"
                            color: Style.dim
                            font { family: Style.iconFont; pixelSize: Style.s(12) }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(win.cpuTemp) + "°"
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(12); weight: Font.DemiBold }
                        }
                    }
                }
                // Battery
                Item {
                    visible: win.hasBattery
                    width: parent.width * 0.22
                    height: parent.height
                    BatteryIcon {
                        anchors.centerIn: parent
                        percent: win.batPct
                        charging: win.charging
                        color: win.batColor
                        iconHeight: Style.s(12)
                    }
                }
            }
        }

        // ── expanded: sideways bar graphs + network throughput ──
        View {
            active: win.expanded
            width: Style.s(340) - Style.s(40)
            height: expandedCol.implicitHeight

            ColumnLayout {
                id: expandedCol
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Style.s(12)

                StatBar {
                    Layout.fillWidth: true
                    icon: "\uf4bc"
                    label: "CPU"
                    value: Math.round(win.cpuFrac * 100) + "%  ·  " + Math.round(win.cpuTemp) + " °C"
                    fraction: win.cpuFrac
                    barColor: win.levelColor(Math.max(win.cpuFrac, win.cpuTemp / 100))
                }
                StatBar {
                    Layout.fillWidth: true
                    icon: "\uefc5"
                    label: "Memory"
                    value: win.memUsedGb.toFixed(1) + " / " + win.memTotalGb.toFixed(1) + " GB"
                    fraction: win.memFrac
                    barColor: win.levelColor(win.memFrac)
                }
                StatBar {
                    visible: win.hasGpu
                    Layout.fillWidth: true
                    icon: "\uf108"
                    label: "GPU"
                    value: Math.round(win.gpuUtil) + "%  ·  " + Math.round(win.gpuTemp) + " °C"
                    fraction: win.gpuUtil / 100
                    barColor: win.levelColor(Math.max(win.gpuUtil / 100, win.gpuTemp / 100))
                }
                StatBar {
                    visible: win.hasBattery
                    Layout.fillWidth: true
                    icon: win.charging ? "\uf0e7" : "\uf240"
                    label: "Battery"
                    value: Math.round(win.batPct) + "%"
                    detail: win.batDetail
                    fraction: win.batPct / 100
                    barColor: win.batColor
                }

                // Live network throughput pill row
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Style.s(30)
                    radius: Style.s(10)
                    color: "#1c1c1e"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Style.s(12)
                        anchors.rightMargin: Style.s(12)
                        spacing: Style.s(8)

                        Text {
                            text: "\uf063"
                            color: Style.green
                            font { family: Style.iconFont; pixelSize: Style.s(11) }
                        }
                        Text {
                            text: win.fmtSpeed(win.netDownBps)
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "\uf062"
                            color: "#0a84ff"
                            font { family: Style.iconFont; pixelSize: Style.s(11) }
                        }
                        Text {
                            text: win.fmtSpeed(win.netUpBps)
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                        }
                    }
                }
            }
        }
    }
}
