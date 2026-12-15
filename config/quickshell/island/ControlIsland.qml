import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire

PanelWindow {
    id: win
    required property var modelData
    screen: modelData

    anchors { top: true; right: true }
    margins.right: Style.s(12)
    implicitWidth: Style.s(620)
    implicitHeight: Style.s(720)
    exclusiveZone: -1                     // overlay without displacing windows
    color: "transparent"
    WlrLayershell.namespace: "dynamic-island-control"
    WlrLayershell.layer: WlrLayer.Top
    // layer-shell windows get no keyboard input by default; needed for the password box
    WlrLayershell.keyboardFocus: win.expanded ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: Region {
        regions: [
            Region { item: island },
            Region { item: trayIsland }
        ]
    }

    Component.onCompleted: blReadProc.running = true

    // ───────────────────────── Audio (Pipewire) ─────────────────────────
    readonly property PwNode sink: AudioService.defaultSink
    readonly property bool audioMuted: sink?.audio?.muted ?? false
    readonly property real audioVolume: sink?.audio?.volume ?? 0
    property bool audioPickerOpen: false

    function volumeIcon() {
        if (audioMuted || audioVolume <= 0) return String.fromCodePoint(0xF0581)
        return audioVolume < 0.5 ? "\uf027" : "\uf028"
    }

    function setVolume(v) {
        if (sink && sink.audio) {
            sink.audio.volume = Math.max(0, Math.min(1.0, v))
            if (audioMuted && v > 0) sink.audio.muted = false
        }
    }

    function toggleMute() {
        if (sink && sink.audio) {
            sink.audio.muted = !sink.audio.muted
        }
    }

    // ───────────────────────── Screen Brightness ─────────────────────────
    property real brightness: 0.5

    Process {
        id: blReadProc
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do [ -d \"$d\" ] || continue; c=$(cat \"$d/brightness\" 2>/dev/null || echo 0); m=$(cat \"$d/max_brightness\" 2>/dev/null || echo 1); if [ \"$c\" -gt 0 ]; then awk -v c=\"$c\" -v m=\"$m\" 'BEGIN { print c / m }'; exit; fi; done; for d in /sys/class/backlight/*; do [ -d \"$d\" ] || continue; c=$(cat \"$d/brightness\" 2>/dev/null || echo 0); m=$(cat \"$d/max_brightness\" 2>/dev/null || echo 1); awk -v c=\"$c\" -v m=\"$m\" 'BEGIN { print c / m }'; exit; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const val = parseFloat(text.trim())
                if (!isNaN(val)) {
                    // Map 1%..100% to 0..1 so that minimum brightness (1%) puts slider all the way left
                    if (val <= 0.015) win.brightness = 0
                    else win.brightness = Math.max(0, Math.min(1, (val - 0.01) / 0.99))
                }
            }
        }
    }

    Process {
        id: blSetProc
        property string targetPct: "50%"
        command: ["sh", "-c", "if [ -x $HOME/.config/hypr/scripts/backlight.sh ]; then $HOME/.config/hypr/scripts/backlight.sh " + targetPct + "; else brightnessctl set " + targetPct + "; fi"]
        onExited: blReadProc.running = true
    }

    function setBrightness(v) {
        const clamped = Math.max(0, Math.min(1, v))
        win.brightness = clamped
        // When slider is all the way left (0), set hardware brightness to 1%
        const pct = Math.max(1, Math.min(100, Math.round(1 + clamped * 99)))
        blSetProc.targetPct = pct + "%"
        blSetProc.running = true
    }

    // ───────────────────────── State & Tab Navigation ─────────────────────────

    property bool expanded: false
    // Active menu tab: "wifi", "bluetooth", "actions"
    property string activeTab: "actions"

    Timer { id: expandTimer; interval: 180; onTriggered: win.expanded = true }
    Timer { id: collapseTimer; interval: 350; onTriggered: if (win.pendingSsid === "") win.expanded = false }

    // ───────────────────────── Wi-Fi / Ethernet Data ─────────────────────────

    property string ethStatus: "disconnected" // connected, disconnected
    property string wifiSsid: ""
    property int wifiSignal: 0
    property bool wifiConnected: false
    property var networks: []
    property string pendingSsid: ""
    property string pendingPassword: ""
    property string wifiMessage: ""
    property bool wifiScanning: false

    // Quick active Wi-Fi / Ethernet state poll
    Process {
        id: netStatusProc
        command: ["sh", "-c", "eth=$(nmcli -t -f TYPE,STATE dev status | grep '^ethernet:connected'); if [ -n \"$eth\" ]; then echo \"ETH\"; else nmcli -t -f active,ssid,signal dev wifi | grep '^yes:' | head -1; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.trim()
                if (line === "ETH") {
                    win.ethStatus = "connected"
                    win.wifiConnected = false
                } else if (line.startsWith("yes:")) {
                    win.ethStatus = "disconnected"
                    win.wifiConnected = true
                    const parts = line.split(":")
                    win.wifiSsid = parts[1] || ""
                    win.wifiSignal = parseInt(parts[2]) || 0
                } else {
                    win.ethStatus = "disconnected"
                    win.wifiConnected = false
                    win.wifiSsid = ""
                    win.wifiSignal = 0
                }
            }
        }
    }

    Timer {
        interval: 4000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: if (!netStatusProc.running) netStatusProc.running = true
    }

    // Wi-Fi list scanner
    Process {
        id: listWifiProc
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                win.wifiScanning = false
                const best = {}
                for (const line of text.trim().split("\n")) {
                    if (!line) continue
                    const f = line.replace(/\\:/g, "\u0001").split(":").map(s => s.replace(/\u0001/g, ":"))
                    const ssid = f[1]
                    if (!ssid) continue
                    const n = { ssid: ssid, signal: parseInt(f[2]) || 0, secure: f[3] !== "" && f[3] !== "--", active: f[0] === "*" }
                    const o = best[ssid]
                    if (!o || n.active || (!o.active && n.signal > o.signal)) best[ssid] = n
                }
                if (!savedProc.running) savedProc.running = true
                win.networks = Object.values(best).sort((a, b) => (b.active - a.active) || (b.signal - a.signal))
            }
        }
    }

    Process {
        id: rescanWifiProc
        command: ["nmcli", "dev", "wifi", "rescan"]
        onExited: listWifiProc.running = true
    }

    property var savedSsids: []
    Process {
        id: savedProc
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE con show | sed -n 's/:802-11-wireless$//p' | while IFS= read -r n; do nmcli -g 802-11-wireless.ssid con show \"$n\" 2>/dev/null; done"]
        stdout: StdioCollector {
            onStreamFinished: win.savedSsids = text.trim().split("\n").filter(x => x)
        }
    }

    function scanWifi() {
        win.wifiScanning = true
        rescanWifiProc.running = true
    }

    readonly property string connectScript: [
        "saved=$(nmcli -t -f NAME,TYPE con show | sed -n 's/:802-11-wireless$//p' | while IFS= read -r n; do",
        "  [ \"$(nmcli -g 802-11-wireless.ssid con show \"$n\" 2>/dev/null)\" = \"$1\" ] && { echo \"$n\"; break; }",
        "done)",
        "if [ -n \"$2\" ]; then nmcli dev wifi connect \"$1\" password \"$2\"",
        "elif [ -n \"$saved\" ]; then nmcli con up \"$saved\"",
        "else nmcli dev wifi connect \"$1\"; fi"
    ].join("\n")

    Process {
        id: connectWifiProc
        property string targetSsid
        property string targetPw
        command: ["sh", "-c", win.connectScript, "sh", targetSsid, targetPw]
        stderr: StdioCollector { id: connErr }
        onExited: (code) => {
            if (code === 0) {
                win.wifiMessage = ""
                win.pendingSsid = ""
                win.pendingPassword = ""
                netStatusProc.running = true
                listWifiProc.running = true
            } else if (!targetPw && win.networks.find(n => n.ssid === targetSsid)?.secure) {
                win.wifiMessage = ""
                win.pendingSsid = targetSsid
            } else {
                win.wifiMessage = connErr.text.trim().split("\n")[0] || ("Could not connect to " + targetSsid)
            }
        }
    }

    function connectToWifi(ssid, pw) {
        win.wifiMessage = "Connecting to " + ssid + "..."
        connectWifiProc.targetSsid = ssid
        connectWifiProc.targetPw = pw
        connectWifiProc.running = true
    }

    // ───────────────────────── Bluetooth Data ─────────────────────────

    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: btAdapter?.enabled ?? false

    // Bluetooth discovery mode state
    property bool btScanning: false

    readonly property var allBtDevices: Bluetooth.devices.values
    readonly property var connectedBtDevices: allBtDevices.filter(d => d.connected)
    readonly property var pairedBtDevices: allBtDevices.filter(d => d.paired && !d.connected)

    // Discovered devices: filtered to only those with a friendly name and not a raw MAC address
    readonly property var discoveredBtDevices: {
        if (!btScanning) return []
        return allBtDevices.filter(d => {
            if (d.connected || d.paired) return false
            const n = (d.name || "").trim()
            if (!n) return false
            // ignore if name is just MAC address XX:XX:XX:XX:XX:XX or XX-XX-XX-XX-XX-XX
            if (/^([0-9A-Fa-f]{2}[:-]){5}([0-9A-Fa-f]{2})$/.test(n)) return false
            return true
        })
    }

    readonly property string btStatusText: {
        const count = connectedBtDevices.length
        if (count === 0) return ""
        if (count === 1) return connectedBtDevices[0].name || "Connected"
        return count + " Devices"
    }

    // Scan timer: stop discovering automatically after 20 seconds
    Timer {
        id: btScanTimeout
        interval: 20000
        onTriggered: {
            win.btScanning = false
            if (win.btAdapter) win.btAdapter.discovering = false
        }
    }

    function toggleBtScan() {
        if (!win.btScanning) {
            win.btScanning = true
            if (win.btAdapter) win.btAdapter.discovering = true
            btScanTimeout.restart()
        } else {
            win.btScanning = false
            if (win.btAdapter) win.btAdapter.discovering = false
            btScanTimeout.stop()
        }
    }

    function connectBtDevice(device) {
        if (device.connected) {
            device.disconnect()
        } else if (device.paired) {
            device.connect()
        } else {
            // Pair & connect newly discovered device
            device.pair()
            // Turn off scanning mode once user selects device
            win.btScanning = false
            if (win.btAdapter) win.btAdapter.discovering = false
        }
    }

    // ───────────────────────── General Actions / DND ─────────────────────────

    readonly property bool dndEnabled: NotificationCenter.dndEnabled

    function toggleDnd() {
        NotificationCenter.dndEnabled = !NotificationCenter.dndEnabled
        if (NotificationCenter.dndEnabled) {
            NotificationCenter.isBannerActive = false
            NotificationCenter.currentBanner = null
        }
    }

    Process {
        id: toggleWifiPowerProc
        property bool turnOn: true
        command: ["nmcli", "radio", "wifi", turnOn ? "on" : "off"]
        onExited: netStatusProc.running = true
    }

    Process {
        id: unblockBtProc
        command: ["rfkill", "unblock", "bluetooth"]
        onExited: enableBtTimer.start()
    }
    Timer {
        id: enableBtTimer
        interval: 500
        onTriggered: if (win.btAdapter) win.btAdapter.enabled = true
    }

    function setBtPower(enable) {
        if (enable) unblockBtProc.running = true
        else if (win.btAdapter) win.btAdapter.enabled = false
    }

    Process {
        id: wlogoutProc
        command: [
            "sh", "-c",
            Compositor.isKde
                ? "qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptAll 2>/dev/null || wlogout"
                : "wlogout"
        ]
    }

    // ───────────────────────── Quick Utilities (Caffeine, Night Light, Screenshot/Record) ─────────────────────────

    property bool caffeineActive: false
    Process {
        id: caffeineProc
        command: ["systemd-inhibit", "--what=idle", "--who=qs-bar", "--why=Caffeine mode", "sleep", "infinity"]
        running: win.caffeineActive
        onExited: win.caffeineActive = false
    }
    function toggleCaffeine() {
        win.caffeineActive = !win.caffeineActive
    }

    property bool nightLightActive: false
    Process {
        id: nightLightCheckProc
        command: ["sh", "-c", "pgrep -x hyprsunset >/dev/null 2>&1 || pgrep -x wlsunset >/dev/null 2>&1 || pgrep -x gammastep >/dev/null 2>&1"]
        onExited: code => win.nightLightActive = (code === 0)
    }
    Process {
        id: nightLightToggleProc
        property bool enable: false
        command: [
            "sh", "-c",
            enable
                ? "if command -v hyprsunset >/dev/null 2>&1; then nohup hyprsunset -t 4000 >/dev/null 2>&1 & " +
                  "elif command -v wlsunset >/dev/null 2>&1; then nohup wlsunset -T 4000 >/dev/null 2>&1 & " +
                  "elif command -v gammastep >/dev/null 2>&1; then nohup gammastep -O 4000 >/dev/null 2>&1 & fi"
                : "pkill -x hyprsunset 2>/dev/null; pkill -x wlsunset 2>/dev/null; pkill -x gammastep 2>/dev/null; true"
        ]
        onExited: nightLightCheckProc.running = true
    }
    function toggleNightLight() {
        nightLightToggleProc.enable = !win.nightLightActive
        win.nightLightActive = !win.nightLightActive
        nightLightToggleProc.running = true
    }

    // Region screenshot (collapses island briefly first so the island isn't captured)
    Timer {
        id: screenshotDelayTimer
        interval: 260
        onTriggered: screenshotProc.running = true
    }
    Process {
        id: screenshotProc
        command: [
            "sh", "-c",
            "if command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then " +
            "  geo=$(slurp 2>/dev/null) || exit 0; " +
            "  mkdir -p \"$HOME/Pictures/Screenshots\"; " +
            "  f=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\"; " +
            "  grim -g \"$geo\" \"$f\" && (command -v wl-copy >/dev/null 2>&1 && wl-copy < \"$f\" || true) && " +
            "  notify-send -a qs-bar 'Screenshot saved' \"$f\"; " +
            "elif command -v hyprshot >/dev/null 2>&1; then " +
            "  hyprshot -m region; " +
            "fi"
        ]
    }
    function takeScreenshot() {
        win.expanded = false
        screenshotDelayTimer.restart()
    }

    // Screen recording toggle via wf-recorder (right-click on Screenshot button)
    Process {
        id: recordProc
        command: [
            "sh", "-c",
            "mkdir -p \"$HOME/Videos\"; " +
            "f=\"$HOME/Videos/rec-$(date +%Y%m%d-%H%M%S).mp4\"; " +
            "wf-recorder -f \"$f\" && notify-send -a qs-bar 'Recording saved' \"$f\""
        ]
        onExited: AudioService.screenRecording = false
    }
    Process {
        id: stopRecordProc
        command: ["pkill", "-INT", "-x", "wf-recorder"]
        onExited: AudioService.screenRecording = false
    }
    function toggleRecording() {
        if (AudioService.screenRecording) {
            stopRecordProc.running = true
        } else {
            win.expanded = false
            AudioService.screenRecording = true
            recordProc.running = true
        }
    }

    // ───────────────────────── Lenovo Legion Controls ─────────────────────────

    property bool hasConservation: false
    property bool conservationMode: false
    property string conservationPath: ""

    Process {
        id: readConservationProc
        command: ["sh", "-c", "for f in /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode; do [ -f \"$f\" ] && echo \"$f $(cat \"$f\" 2>/dev/null)\" && exit 0; done; echo \"NONE\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim()
                if (!s || s === "NONE") {
                    win.hasConservation = false
                    return
                }
                const parts = s.split(/\s+/)
                if (parts.length >= 2) {
                    win.hasConservation = true
                    win.conservationPath = parts[0]
                    win.conservationMode = parts[1] === "1"
                }
            }
        }
    }

    Process {
        id: setConservationProc
        property string targetVal: "1"
        command: [
            "sh", "-c",
            "f=\"$1\"; v=\"$2\"; " +
            "if [ -w \"$f\" ]; then printf '%s' \"$v\" > \"$f\"; " +
            "else pkexec sh -c 'printf \"%s\" \"$2\" > \"$1\"' _ \"$f\" \"$v\"; fi",
            "sh", win.conservationPath, targetVal
        ]
        onExited: readConservationProc.running = true
    }

    function toggleConservationMode() {
        if (!win.hasConservation || !win.conservationPath) return
        setConservationProc.targetVal = win.conservationMode ? "0" : "1"
        setConservationProc.running = true
    }

    // Power Profile: "power-saver" (blue), "balanced" (white), "performance" (red)
    property string legionPowerProfile: "power-saver"

    Process {
        id: readProfileProc
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim()
                if (p === "performance" || p === "balanced" || p === "power-saver") {
                    win.legionPowerProfile = p
                }
            }
        }
    }

    Process {
        id: setProfileProc
        property string targetProfile: "balanced"
        command: ["powerprofilesctl", "set", targetProfile]
        onExited: readProfileProc.running = true
    }

    function cyclePowerProfile() {
        if (legionPowerProfile === "power-saver") setProfileProc.targetProfile = "balanced"
        else if (legionPowerProfile === "balanced") setProfileProc.targetProfile = "performance"
        else setProfileProc.targetProfile = "power-saver"
        setProfileProc.running = true
    }

    // Fan RPM speeds (fan1 and fan2 from lenovo_wmi_other hwmon)
    property int fan1Rpm: 0
    property int fan2Rpm: 0

    Process {
        id: fanRpmProc
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do if [ \"$(cat $h/name 2>/dev/null)\" = \"lenovo_wmi_other\" ]; then echo \"$(cat $h/fan1_input 2>/dev/null || echo 0) $(cat $h/fan2_input 2>/dev/null || echo 0)\"; exit; fi; done; echo \"0 0\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(/\s+/).map(Number)
                if (parts.length >= 2) {
                    win.fan1Rpm = parts[0] || 0
                    win.fan2Rpm = parts[1] || 0
                }
            }
        }
    }

    Timer {
        interval: 3000; running: Style.enableLegion; repeat: true; triggeredOnStart: true
        onTriggered: {
            if (!readProfileProc.running) readProfileProc.running = true
            if (!readConservationProc.running) readConservationProc.running = true
            if (win.expanded && !fanRpmProc.running) fanRpmProc.running = true
            if (win.expanded && !blReadProc.running) blReadProc.running = true
        }
    }

    // ───────────────────────── Dimensions ─────────────────────────

    // Dynamic width based exactly on content with 28px horizontal padding (14px on each side)
    readonly property int idleW: (typeof idleContent !== "undefined" && idleContent ? idleContent.width : Style.s(100)) + Style.s(28)
    readonly property int expandedH: {
        if (win.activeTab !== "actions") return Style.s(420)
        return Math.max(Style.s(380), expandedMenuCol.implicitHeight + Style.s(32))
    }

    // ───────────────────────── The Island Frame ─────────────────────────

    TrayIsland {
        id: trayIsland
        parentWindow: win
        anchors.right: island.left
        anchors.rightMargin: Style.s(8)
        y: Style.gap
    }

    Rectangle {
        id: island
        anchors.right: parent.right
        y: Style.gap
        width: win.expanded ? Style.s(360) : win.idleW
        height: win.expanded ? win.expandedH : Style.compactH
        radius: Math.min(height / 2, Style.s(34))
        color: Style.bg
        clip: true

        Behavior on width  { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        HoverHandler {
            onHoveredChanged: {
                if (hovered) {
                    collapseTimer.stop()
                    expandTimer.restart()
                    if (win.networks.length === 0) listWifiProc.running = true
                    if (!blReadProc.running) blReadProc.running = true
                    if (!nightLightCheckProc.running) nightLightCheckProc.running = true
                } else {
                    expandTimer.stop()
                    collapseTimer.restart()
                }
            }
        }

        // ═════════════════════════ IDLE VIEW ═════════════════════════
        View {
            active: !win.expanded
            width: idleContent.width
            height: Style.compactH

            Row {
                id: idleContent
                anchors.centerIn: parent
                spacing: Style.s(10)

                // Wi-Fi / Ethernet Section
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.s(6)

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.ethStatus === "connected" ? "\uf796" : (win.wifiConnected ? "" : "\uf1eb")
                        visible: win.ethStatus === "connected" || !win.wifiConnected
                        color: (win.ethStatus === "connected" || win.wifiConnected) ? Style.text : Style.dim
                        font { family: Style.iconFont; pixelSize: Style.s(13) }
                    }

                    SignalBars {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: win.ethStatus !== "connected" && win.wifiConnected
                        signalPercent: win.wifiSignal
                        activeColor: Style.text
                        inactiveColor: Style.track
                        maxBarHeight: Style.s(12)
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.ethStatus === "connected" ? "Ethernet" : (win.wifiSsid || "Offline")
                        color: (win.ethStatus === "connected" || win.wifiConnected) ? Style.text : Style.dim
                        font { family: Style.font; pixelSize: Style.s(12); weight: Font.Medium }
                    }
                }

                // Bluetooth section (only shown when device is connected)
                Row {
                    id: btRow
                    visible: win.connectedBtDevices.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.s(6)

                    Rectangle {
                        width: Math.max(1, Style.s(1)); height: Style.s(12)
                        color: Style.track
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uf293"
                        color: "#007aff"
                        font { family: Style.iconFont; pixelSize: Style.s(13) }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.btStatusText
                        color: Style.text
                        font { family: Style.font; pixelSize: Style.s(12); weight: Font.Medium }
                    }
                }
            }
        }

        // ═════════════════════════ EXPANDED MENU ═════════════════════════
        View {
            active: win.expanded
            width: Style.s(360) - Style.s(32)
            height: win.expandedH - Style.s(32)

            ColumnLayout {
                id: expandedMenuCol
                anchors.fill: parent
                spacing: Style.s(12)

                // ── Top Navigation Tabs ──
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.s(6)

                    // Wi-Fi Tab Button
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Style.s(30)
                        radius: Style.s(8)
                        color: win.activeTab === "wifi" ? "#2c2c2e" : (wTabMa.containsMouse ? "#1c1c1e" : "transparent")
                        Row {
                            anchors.centerIn: parent
                            spacing: Style.s(6)
                            Text {
                                text: "\uf1eb"
                                color: win.wifiConnected ? Style.green : Style.text
                                font { family: Style.iconFont; pixelSize: Style.s(12) }
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: "Wi-Fi"
                                color: win.activeTab === "wifi" ? Style.text : Style.dim
                                font { family: Style.font; pixelSize: Style.s(12); weight: win.activeTab === "wifi" ? Font.DemiBold : Font.Normal }
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: wTabMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.activeTab = "wifi"
                        }
                    }

                    // Bluetooth Tab Button
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Style.s(30)
                        radius: Style.s(8)
                        color: win.activeTab === "bluetooth" ? "#2c2c2e" : (bTabMa.containsMouse ? "#1c1c1e" : "transparent")
                        Row {
                            anchors.centerIn: parent
                            spacing: Style.s(6)
                            Text {
                                text: "\uf293"
                                color: win.btEnabled ? "#007aff" : Style.dim
                                font { family: Style.iconFont; pixelSize: Style.s(12) }
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: "Bluetooth"
                                color: win.activeTab === "bluetooth" ? Style.text : Style.dim
                                font { family: Style.font; pixelSize: Style.s(12); weight: win.activeTab === "bluetooth" ? Font.DemiBold : Font.Normal }
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: bTabMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.activeTab = "bluetooth"
                        }
                    }

                    // Actions Tab Button
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Style.s(30)
                        radius: Style.s(8)
                        color: win.activeTab === "actions" ? "#2c2c2e" : (aTabMa.containsMouse ? "#1c1c1e" : "transparent")
                        Row {
                            anchors.centerIn: parent
                            spacing: Style.s(6)
                            Text {
                                text: "\uf013"
                                color: Style.text
                                font { family: Style.iconFont; pixelSize: Style.s(12) }
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: "Controls"
                                color: win.activeTab === "actions" ? Style.text : Style.dim
                                font { family: Style.font; pixelSize: Style.s(12); weight: win.activeTab === "actions" ? Font.DemiBold : Font.Normal }
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: aTabMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.activeTab = "actions"
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(1, Style.s(1))
                    color: Style.track
                }

                // ── TAB 1: WI-FI MENU ──
                ColumnLayout {
                    visible: win.activeTab === "wifi"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Style.s(8)

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Available Networks"
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                            Layout.fillWidth: true
                        }
                        IconButton {
                            text: "\uf021"
                            size: Style.s(13)
                            color: win.wifiScanning ? Style.green : Style.dim
                            onClicked: win.scanWifi()
                        }
                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: Style.s(4)
                        model: win.networks

                        delegate: Column {
                            id: netItem
                            required property var modelData
                            width: ListView.view.width
                            spacing: Style.s(3)

                            Rectangle {
                                width: parent.width
                                height: Style.s(36)
                                radius: Style.s(8)
                                color: netItem.modelData.active ? "#25342a" : (netMa.containsMouse ? "#1c1c1e" : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(8)
                                    spacing: Style.s(8)

                                    SignalBars {
                                        signalPercent: netItem.modelData.signal
                                        activeColor: netItem.modelData.active ? Style.green : Style.text
                                        inactiveColor: Style.track
                                        maxBarHeight: Style.s(11)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: netItem.modelData.ssid
                                        color: netItem.modelData.active ? Style.green : Style.text
                                        font { family: Style.font; pixelSize: Style.s(12); weight: netItem.modelData.active ? Font.DemiBold : Font.Normal }
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: win.savedSsids.indexOf(netItem.modelData.ssid) >= 0
                                        text: "Saved"
                                        color: Style.dim
                                        font { family: Style.font; pixelSize: Style.s(10) }
                                    }

                                    Text {
                                        visible: netItem.modelData.secure
                                        text: "\uf023"
                                        color: Style.dim
                                        font { family: Style.iconFont; pixelSize: Style.s(11) }
                                    }
                                }

                                MouseArea {
                                    id: netMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (netItem.modelData.active) return
                                        if (win.pendingSsid === netItem.modelData.ssid) {
                                             win.pendingSsid = ""
                                        } else {
                                            // saved profile connects directly; if that fails on a
                                            // secured network the password prompt is shown
                                            win.pendingSsid = ""
                                            win.connectToWifi(netItem.modelData.ssid, "")
                                        }
                                    }
                                }
                            }

                            // Password Input Prompt for Secured Networks
                            Rectangle {
                                visible: win.pendingSsid === netItem.modelData.ssid
                                width: parent.width
                                height: Style.s(34)
                                radius: Style.s(6)
                                color: "#22ffffff"
                                onVisibleChanged: if (visible) focusTimer.restart()
                                Timer { id: focusTimer; interval: 80; onTriggered: pwInput.forceActiveFocus() }
                                MouseArea { anchors.fill: parent; onClicked: pwInput.forceActiveFocus() }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(6)

                                    TextInput {
                                        id: pwInput
                                        Layout.fillWidth: true
                                        echoMode: TextInput.Password
                                        color: Style.text
                                        font { family: Style.font; pixelSize: Style.s(12) }
                                        selectByMouse: true
                                        onAccepted: win.connectToWifi(netItem.modelData.ssid, text)
                                        Keys.onEscapePressed: win.pendingSsid = ""

                                        Text {
                                            visible: parent.text === ""
                                            text: "Enter Wi-Fi Password..."
                                            color: Style.dim
                                            font: parent.font
                                        }
                                    }

                                    IconButton {
                                        text: "\uf00c"
                                        size: Style.s(13)
                                        color: Style.green
                                        onClicked: win.connectToWifi(netItem.modelData.ssid, pwInput.text)
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: win.wifiMessage !== ""
                        text: win.wifiMessage
                        color: Style.orange
                        font { family: Style.font; pixelSize: Style.s(11) }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // ── TAB 2: BLUETOOTH MENU ──
                ColumnLayout {
                    visible: win.activeTab === "bluetooth"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Style.s(8)

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: !win.btEnabled ? "Bluetooth is Off" : (win.btScanning ? "Scanning for devices..." : "Bluetooth Devices")
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                            Layout.fillWidth: true
                        }

                        // Scan Toggle Button (search icon)
                        IconButton {
                            visible: win.btEnabled
                            text: "\uf002"
                            size: Style.s(13)
                            color: win.btScanning ? Style.green : Style.dim
                            onClicked: win.toggleBtScan()
                        }
                    }

                    // Device List
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: Style.s(4)
                        // When scanning: display discovered devices only (clearing paired/connected to give space)
                        // When not scanning: display connected first, followed by paired
                        model: win.btScanning ? win.discoveredBtDevices : win.connectedBtDevices.concat(win.pairedBtDevices)

                        delegate: Rectangle {
                            id: btItem
                            required property var modelData
                            width: ListView.view.width
                            height: Style.s(40)
                            radius: Style.s(8)
                            color: modelData.connected ? "#1e2e3d" : (btMa.containsMouse ? "#1c1c1e" : "transparent")

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(8)
                                spacing: Style.s(10)

                                Text {
                                    text: "\uf293"
                                    color: btItem.modelData.connected ? "#007aff" : Style.dim
                                    font { family: Style.iconFont; pixelSize: Style.s(14) }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        Layout.fillWidth: true
                                        text: btItem.modelData.name || btItem.modelData.address
                                        color: btItem.modelData.connected ? "#007aff" : Style.text
                                        font { family: Style.font; pixelSize: Style.s(12); weight: btItem.modelData.connected ? Font.DemiBold : Font.Normal }
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: btItem.modelData.connected ? "Connected" : (btItem.modelData.paired ? "Paired" : "Discovered")
                                        color: Style.dim
                                        font { family: Style.font; pixelSize: Style.s(10) }
                                    }
                                }

                                Text {
                                    visible: btItem.modelData.batteryAvailable
                                    text: Math.round(btItem.modelData.battery * 100) + "%"
                                    color: Style.dim
                                    font { family: Style.font; pixelSize: Style.s(11) }
                                }
                            }

                            MouseArea {
                                id: btMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.connectBtDevice(btItem.modelData)
                            }
                        }
                    }
                }

                // ── TAB 3: ACTIONS & CONTROLS ──
                ColumnLayout {
                    visible: win.activeTab === "actions"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Style.s(12)

                    Text {
                        text: "Quick Controls"
                        color: Style.dim
                        font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                    }

                    // Single horizontal row of 4 Action Buttons (Apple Control Center style)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Style.s(10)

                        // Wi-Fi Toggle Button
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(68)
                            radius: Style.s(16)
                            color: win.wifiConnected ? "#243328" : "#1c1c1e"

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(Style.s(42), parent.width - Style.s(16))
                                height: width
                                radius: width / 2
                                color: win.wifiConnected ? Style.green : "#2c2c2e"
                                Text {
                                    anchors.centerIn: parent
                                    text: "\uf1eb"
                                    color: win.wifiConnected ? "#000000" : Style.text
                                    font { family: Style.iconFont; pixelSize: Style.s(16) }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    toggleWifiPowerProc.turnOn = !win.wifiConnected
                                    toggleWifiPowerProc.running = true
                                }
                            }
                        }

                        // Bluetooth Toggle Button
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(68)
                            radius: Style.s(16)
                            color: win.btEnabled ? "#1a2c3d" : "#1c1c1e"

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(Style.s(42), parent.width - Style.s(16))
                                height: width
                                radius: width / 2
                                color: win.btEnabled ? "#007aff" : "#2c2c2e"
                                Text {
                                    anchors.centerIn: parent
                                    text: "\uf293"
                                    color: win.btEnabled ? "#ffffff" : Style.text
                                    font { family: Style.iconFont; pixelSize: Style.s(16) }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.setBtPower(!win.btEnabled)
                            }
                        }

                        // Do Not Disturb (DND) Button
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(68)
                            radius: Style.s(16)
                            color: win.dndEnabled ? "#3a2b16" : "#1c1c1e"

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(Style.s(42), parent.width - Style.s(16))
                                height: width
                                radius: width / 2
                                color: win.dndEnabled ? Style.orange : "#2c2c2e"
                                Text {
                                    anchors.centerIn: parent
                                    text: "\uf1f6"
                                    color: win.dndEnabled ? "#000000" : Style.text
                                    font { family: Style.iconFont; pixelSize: Style.s(16) }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.toggleDnd()
                            }
                        }

                        // Power Options (wlogout) Button
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(68)
                            radius: Style.s(16)
                            color: "#1c1c1e"

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(Style.s(42), parent.width - Style.s(16))
                                height: width
                                radius: width / 2
                                color: "#2c2c2e"
                                Text {
                                    anchors.centerIn: parent
                                    text: "\uf011"
                                    color: Style.red
                                    font { family: Style.iconFont; pixelSize: Style.s(16) }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.expanded = false
                                    wlogoutProc.running = true
                                }
                            }
                        }
                    }

                    // Second horizontal row of 4 Utility Toggles (Mic Mute, Caffeine, Night Light, Screenshot/Record)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Style.s(10)

                        // Mic Mute Toggle
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(44)
                            radius: Style.s(14)
                            color: AudioService.micMuted ? "#3b1e1e" : (AudioService.micInUse ? "#3a2b16" : "#1c1c1e")

                            Row {
                                anchors.centerIn: parent
                                spacing: Style.s(5)
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: AudioService.micMuted ? "\uf131" : "\uf130"
                                    color: AudioService.micMuted ? Style.red : (AudioService.micInUse ? Style.orange : Style.text)
                                    font { family: Style.iconFont; pixelSize: Style.s(14) }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.toggleMicMute()
                            }
                        }

                        // Caffeine (Keep Awake) Toggle
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(44)
                            radius: Style.s(14)
                            color: win.caffeineActive ? "#3a2b16" : "#1c1c1e"

                            Text {
                                anchors.centerIn: parent
                                text: "\uf0f4"
                                color: win.caffeineActive ? Style.orange : Style.text
                                font { family: Style.iconFont; pixelSize: Style.s(14) }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.toggleCaffeine()
                            }
                        }

                        // Night Light Toggle
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(44)
                            radius: Style.s(14)
                            color: win.nightLightActive ? "#3a2b16" : "#1c1c1e"

                            Text {
                                anchors.centerIn: parent
                                text: "\uf186"
                                color: win.nightLightActive ? Style.orange : Style.text
                                font { family: Style.iconFont; pixelSize: Style.s(14) }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.toggleNightLight()
                            }
                        }

                        // Screenshot (left-click) / Screen Record (right-click)
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(44)
                            radius: Style.s(14)
                            color: AudioService.screenRecording ? "#3b1e1e" : "#1c1c1e"

                            Text {
                                anchors.centerIn: parent
                                text: AudioService.screenRecording ? "\uf04d" : "\uf030"
                                color: AudioService.screenRecording ? Style.red : Style.text
                                font { family: Style.iconFont; pixelSize: Style.s(14) }
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton || AudioService.screenRecording) {
                                        win.toggleRecording()
                                    } else {
                                        win.takeScreenshot()
                                    }
                                }
                            }
                        }
                    }

                    // Display & Sound Capsule Sliders
                    SliderCapsule {
                        Layout.fillWidth: true
                        implicitHeight: Style.s(36)
                        value: win.brightness
                        icon: "\uf185"
                        onMoved: val => win.setBrightness(val)
                    }

                    SliderCapsule {
                        Layout.fillWidth: true
                        implicitHeight: Style.s(36)
                        value: win.audioMuted ? 0 : win.audioVolume
                        icon: win.volumeIcon()
                        onMoved: val => win.setVolume(val)
                        onIconClicked: win.toggleMute()
                    }

                    // Collapsible Audio Output Device Switcher
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: Style.s(32)
                        radius: Style.s(10)
                        color: outputPickerMa.containsMouse ? "#242426" : "#1c1c1e"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Style.s(10)
                            anchors.rightMargin: Style.s(10)
                            spacing: Style.s(8)

                            Text {
                                text: "\uf025"
                                color: Style.dim
                                font { family: Style.iconFont; pixelSize: Style.s(12) }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: AudioService.sinkDisplayName(win.sink)
                                color: Style.text
                                font { family: Style.font; pixelSize: Style.s(11); weight: Font.Medium }
                                elide: Text.ElideRight
                            }
                            Text {
                                text: win.audioPickerOpen ? "\uf077" : "\uf078"
                                color: Style.dim
                                font { family: Style.iconFont; pixelSize: Style.s(10) }
                            }
                        }

                        MouseArea {
                            id: outputPickerMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.audioPickerOpen = !win.audioPickerOpen
                        }
                    }

                    // Expanded Output Device List
                    Rectangle {
                        visible: win.audioPickerOpen
                        Layout.fillWidth: true
                        Layout.preferredHeight: Style.s(100)
                        radius: Style.s(12)
                        color: "#151517"
                        clip: true

                        ListView {
                            anchors.fill: parent
                            anchors.margins: Style.s(4)
                            spacing: Style.s(2)
                            clip: true
                            model: AudioService.outputSinks

                            delegate: Rectangle {
                                id: sinkRow
                                required property var modelData
                                readonly property bool isCurrent: win.sink && modelData && win.sink.id === modelData.id
                                width: ListView.view.width
                                height: Style.s(28)
                                radius: Style.s(7)
                                color: isCurrent ? "#1e2e3d" : (sinkMa.containsMouse ? "#242426" : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Style.s(8)
                                    anchors.rightMargin: Style.s(8)
                                    spacing: Style.s(8)

                                    Text {
                                        Layout.fillWidth: true
                                        text: AudioService.sinkDisplayName(sinkRow.modelData)
                                        color: sinkRow.isCurrent ? "#0a84ff" : Style.text
                                        font { family: Style.font; pixelSize: Style.s(11); weight: sinkRow.isCurrent ? Font.DemiBold : Font.Normal }
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        visible: sinkRow.isCurrent
                                        text: "\uf00c"
                                        color: "#0a84ff"
                                        font { family: Style.iconFont; pixelSize: Style.s(10) }
                                    }
                                }

                                MouseArea {
                                    id: sinkMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        AudioService.selectOutputSink(sinkRow.modelData)
                                        win.audioPickerOpen = false
                                    }
                                }
                            }
                        }
                    }

                    // ── SECTION: LEGION CONTROL ──
                    Rectangle {
                        visible: Style.enableLegion
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.max(1, Style.s(1))
                        color: Style.track
                        Layout.topMargin: Style.s(4)
                        Layout.bottomMargin: Style.s(2)
                    }

                    Text {
                        visible: Style.enableLegion
                        text: "Legion Control"
                        color: Style.dim
                        font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                    }

                    RowLayout {
                        visible: Style.enableLegion
                        Layout.fillWidth: true
                        spacing: Style.s(12)

                        // 1. Power Mode Selection Button (Quiet = Blue, Balanced = White, Performance = Red)
                        Rectangle {
                            Layout.preferredWidth: Style.s(60)
                            Layout.preferredHeight: Style.s(60)
                            radius: Style.s(14)
                            color: win.legionPowerProfile === "power-saver" ? "#14253d" : (win.legionPowerProfile === "performance" ? "#3b1e1e" : "#2a2a2c")

                            Rectangle {
                                anchors.centerIn: parent
                                width: Style.s(38); height: Style.s(38); radius: height / 2
                                color: win.legionPowerProfile === "power-saver" ? "#0a84ff" : (win.legionPowerProfile === "performance" ? Style.red : "#ffffff")

                                Text {
                                    anchors.centerIn: parent
                                    text: "\uf0e7"
                                    color: win.legionPowerProfile === "balanced" ? "#000000" : "#ffffff"
                                    font { family: Style.iconFont; pixelSize: Style.s(16) }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.cyclePowerProfile()
                            }
                        }

                        // 2. Fan Status Card (RPM display for Dual Fans)
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.s(60)
                            radius: Style.s(14)
                            color: "#1c1c1e"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Style.s(12); anchors.rightMargin: Style.s(12)
                                spacing: Style.s(10)

                                Text {
                                    text: String.fromCodePoint(0xF0210) // nf-md-fan
                                    color: (win.fan1Rpm > 0 || win.fan2Rpm > 0) ? Style.green : Style.dim
                                    font { family: Style.iconFont; pixelSize: Style.s(18) }
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: Style.s(2)
                                    Layout.alignment: Qt.AlignVCenter
                                    Text {
                                        text: "Fans (Dual)"
                                        color: Style.dim
                                        font { family: Style.font; pixelSize: Style.s(10); weight: Font.Medium }
                                    }
                                    Text {
                                        text: (win.fan1Rpm === 0 && win.fan2Rpm === 0) ? "0 RPM (Silent)" : (win.fan1Rpm + " / " + win.fan2Rpm + " RPM")
                                        color: Style.text
                                        font { family: Style.font; pixelSize: Style.s(12); weight: Font.DemiBold }
                                    }
                                }
                            }
                        }

                        // 3. Battery Conservation Mode Button (caps charge ~80% for battery longevity)
                        Rectangle {
                            visible: win.hasConservation
                            Layout.preferredWidth: Style.s(60)
                            Layout.preferredHeight: Style.s(60)
                            radius: Style.s(14)
                            color: win.conservationMode ? "#1c3324" : "#1c1c1e"

                            Rectangle {
                                anchors.centerIn: parent
                                width: Style.s(38); height: Style.s(38); radius: height / 2
                                color: win.conservationMode ? Style.green : "#2c2c2e"

                                Text {
                                    anchors.centerIn: parent
                                    text: "\uf242"
                                    color: win.conservationMode ? "#000000" : Style.text
                                    font { family: Style.iconFont; pixelSize: Style.s(15) }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.toggleConservationMode()
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }
        }
    }
}
