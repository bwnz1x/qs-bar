pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// Shared lightweight telemetry singleton for TopBar and StatsDrawer (single poll source).
Singleton {
    id: root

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

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery?.isLaptopBattery ?? false
    readonly property real batPct: {
        const p = battery?.percentage ?? 0
        return p <= 1 ? p * 100 : p
    }
    readonly property bool charging: battery?.state === UPowerDeviceState.Charging
    readonly property bool full: battery?.state === UPowerDeviceState.FullyCharged
    readonly property real watts: Math.abs(battery?.changeRate ?? 0)

    function levelColor(frac) {
        return frac < 0.7 ? Style.fgPrimary : frac < 0.85 ? Style.orange : Style.red
    }
    readonly property color batColor:
        (charging || full) ? Style.green : batPct <= 20 ? Style.red : batPct <= 40 ? Style.orange : Style.fgPrimary

    function fmtTime(sec) {
        if (!sec || sec <= 0) return ""
        const h = Math.floor(sec / 3600), m = Math.round((sec % 3600) / 60)
        return h > 0 ? h + "H " + m + "M" : m + "M"
    }
    function fmtSpeed(bps) {
        if (bps >= 1048576) return (bps / 1048576).toFixed(1) + " MB/S"
        if (bps >= 1024) return Math.round(bps / 1024) + " KB/S"
        return Math.round(bps) + " B/S"
    }
    readonly property string batDetail: {
        if (full) return "FULLY CHARGED"
        const w = watts.toFixed(1) + " W"
        const t = charging ? fmtTime(battery?.timeToFull) : fmtTime(battery?.timeToEmpty)
        if (t === "") return w + (charging ? " // CHARGING" : " // DRAW")
        return w + (charging ? " // " + t + " TO FULL" : " // " + t + " REMAINING")
    }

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
                root.memTotalKb = p[0]
                root.memAvailKb = p[1]
                root.cpuTemp = p[2] / 1000

                const tot = p[3]
                const idle = p[4]
                if (root.prevCpuTotal > 0 && tot > root.prevCpuTotal) {
                    const dTot = tot - root.prevCpuTotal
                    const dIdle = idle - root.prevCpuIdle
                    root.cpuFrac = Math.max(0, Math.min(1, (dTot - dIdle) / dTot))
                }
                root.prevCpuTotal = tot
                root.prevCpuIdle = idle

                const rx = p[5]
                const tx = p[6]
                const nowMs = Date.now()
                if (root.prevNetRx >= 0 && nowMs > root.prevNetMs) {
                    const dt = (nowMs - root.prevNetMs) / 1000
                    root.netDownBps = Math.max(0, (rx - root.prevNetRx) / dt)
                    root.netUpBps = Math.max(0, (tx - root.prevNetTx) / dt)
                }
                root.prevNetRx = rx
                root.prevNetTx = tx
                root.prevNetMs = nowMs
            }
        }
    }

    // GPU polled only when the SYS drawer is open so dGPU can stay suspended on battery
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
                    root.hasGpu = false
                    return
                }
                const parts = s.split(/\s+/).map(Number)
                if (parts.length >= 2 && !isNaN(parts[0]) && !isNaN(parts[1])) {
                    root.hasGpu = true
                    root.gpuUtil = Math.max(0, Math.min(100, parts[0]))
                    root.gpuTemp = Math.max(0, parts[1])
                }
            }
        }
    }

    function pollGpuNow() {
        if (!gpuPoll.running) gpuPoll.running = true
    }

    Timer {
        interval: 2000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: {
            if (!poll.running) poll.running = true
            if (BarState.activeDrawer === "sys" && !gpuPoll.running) gpuPoll.running = true
        }
    }
}
