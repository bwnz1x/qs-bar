import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire

// [ UNIT // CONTROLS ] tabbed drawer: NET, BT, CTRL + OS Chip Presets + Theme Toggle + Legion Unit.
ColumnLayout {
    id: root
    spacing: Style.s(10)

    property string activeTab: "actions" // "wifi" | "bluetooth" | "actions"

    // ───────────────────────── Audio & Brightness ─────────────────────────
    readonly property PwNode sink: AudioService.defaultSink
    readonly property bool audioMuted: sink?.audio?.muted ?? false
    readonly property real audioVolume: sink?.audio?.volume ?? 0
    property bool audioPickerOpen: false
    property real brightness: 0.5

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
        if (sink && sink.audio) sink.audio.muted = !sink.audio.muted
    }

    Process {
        id: blReadProc
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do [ -d \"$d\" ] || continue; c=$(cat \"$d/brightness\" 2>/dev/null || echo 0); m=$(cat \"$d/max_brightness\" 2>/dev/null || echo 1); if [ \"$c\" -gt 0 ]; then awk -v c=\"$c\" -v m=\"$m\" 'BEGIN { print c / m }'; exit; fi; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const val = parseFloat(text.trim())
                if (!isNaN(val)) {
                    root.brightness = val <= 0.015 ? 0 : Math.max(0, Math.min(1, (val - 0.01) / 0.99))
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
        root.brightness = clamped
        blSetProc.targetPct = Math.max(1, Math.min(100, Math.round(1 + clamped * 99))) + "%"
        blSetProc.running = true
    }

    // ───────────────────────── Wi-Fi ─────────────────────────
    property bool wifiConnected: false
    property var networks: []
    property var savedSsids: []
    property string pendingSsid: ""
    property string wifiMessage: ""
    property bool wifiScanning: false

    Process {
        id: netStatusProc
        command: ["sh", "-c", "nmcli -t -f active dev wifi | grep -q '^yes$' && echo ON || echo OFF"]
        stdout: StdioCollector { onStreamFinished: root.wifiConnected = text.trim() === "ON" }
    }
    Process {
        id: listWifiProc
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiScanning = false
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
                root.networks = Object.values(best).sort((a, b) => (b.active - a.active) || (b.signal - a.signal))
            }
        }
    }
    Process {
        id: rescanWifiProc
        command: ["nmcli", "dev", "wifi", "rescan"]
        onExited: listWifiProc.running = true
    }
    Process {
        id: savedProc
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE con show | sed -n 's/:802-11-wireless$//p' | while IFS= read -r n; do nmcli -g 802-11-wireless.ssid con show \"$n\" 2>/dev/null; done"]
        stdout: StdioCollector { onStreamFinished: root.savedSsids = text.trim().split("\n").filter(x => x) }
    }
    function scanWifi() {
        root.wifiScanning = true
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
        command: ["sh", "-c", root.connectScript, "sh", targetSsid, targetPw]
        stderr: StdioCollector { id: connErr }
        onExited: code => {
            if (code === 0) {
                root.wifiMessage = ""
                root.pendingSsid = ""
                netStatusProc.running = true
                listWifiProc.running = true
            } else if (!targetPw && root.networks.find(n => n.ssid === targetSsid)?.secure) {
                root.wifiMessage = ""
                root.pendingSsid = targetSsid
            } else {
                root.wifiMessage = connErr.text.trim().split("\n")[0] || ("CONNECTION FAILED // " + targetSsid)
            }
        }
    }
    function connectToWifi(ssid, pw) {
        root.wifiMessage = "LINKING // " + ssid + "..."
        connectWifiProc.targetSsid = ssid
        connectWifiProc.targetPw = pw
        connectWifiProc.running = true
    }

    Process {
        id: toggleWifiPowerProc
        property bool turnOn: true
        command: ["nmcli", "radio", "wifi", turnOn ? "on" : "off"]
        onExited: netStatusProc.running = true
    }

    // ───────────────────────── Bluetooth ─────────────────────────
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: btAdapter?.enabled ?? false
    property bool btScanning: false
    readonly property var allBtDevices: Bluetooth.devices.values
    readonly property var connectedBtDevices: allBtDevices.filter(d => d.connected)
    readonly property var pairedBtDevices: allBtDevices.filter(d => d.paired && !d.connected)
    readonly property var discoveredBtDevices: {
        if (!btScanning) return []
        return allBtDevices.filter(d => {
            if (d.connected || d.paired) return false
            const n = (d.name || "").trim()
            if (!n || /^([0-9A-Fa-f]{2}[:-]){5}([0-9A-Fa-f]{2})$/.test(n)) return false
            return true
        })
    }

    Timer {
        id: btScanTimeout; interval: 20000
        onTriggered: { root.btScanning = false; if (root.btAdapter) root.btAdapter.discovering = false }
    }
    function toggleBtScan() {
        root.btScanning = !root.btScanning
        if (root.btAdapter) root.btAdapter.discovering = root.btScanning
        if (root.btScanning) btScanTimeout.restart()
        else btScanTimeout.stop()
    }
    function connectBtDevice(device) {
        if (device.connected) device.disconnect()
        else if (device.paired) device.connect()
        else {
            device.pair()
            root.btScanning = false
            if (root.btAdapter) root.btAdapter.discovering = false
        }
    }
    Process {
        id: unblockBtProc
        command: ["rfkill", "unblock", "bluetooth"]
        onExited: enableBtTimer.start()
    }
    Timer { id: enableBtTimer; interval: 500; onTriggered: if (root.btAdapter) root.btAdapter.enabled = true }
    function setBtPower(enable) {
        if (enable) unblockBtProc.running = true
        else if (root.btAdapter) root.btAdapter.enabled = false
    }

    // ───────────────────────── Utilities & DND ─────────────────────────
    readonly property bool dndEnabled: NotificationCenter.dndEnabled
    function toggleDnd() {
        NotificationCenter.dndEnabled = !NotificationCenter.dndEnabled
        if (NotificationCenter.dndEnabled) {
            NotificationCenter.isBannerActive = false
            NotificationCenter.currentBanner = null
        }
    }

    // No Idle-Lock is managed centrally by BarState (stops hypridle + holds systemd-inhibit)

    property bool nightLightActive: false
    Process {
        id: nightLightCheckProc
        command: ["sh", "-c", "pgrep -x hyprsunset >/dev/null 2>&1 || pgrep -x wlsunset >/dev/null 2>&1 || pgrep -x gammastep >/dev/null 2>&1"]
        onExited: code => root.nightLightActive = (code === 0)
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
    function setNightLight(enable) {
        nightLightToggleProc.enable = enable
        root.nightLightActive = enable
        nightLightToggleProc.running = true
    }

    Timer { id: screenshotDelayTimer; interval: 220; onTriggered: screenshotProc.running = true }
    Process {
        id: screenshotProc
        command: [
            "sh", "-c",
            "if command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then " +
            "  geo=$(slurp 2>/dev/null) || exit 0; " +
            "  mkdir -p \"$HOME/Pictures/Screenshots\"; " +
            "  f=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\"; " +
            "  grim -g \"$geo\" \"$f\" && (command -v wl-copy >/dev/null 2>&1 && wl-copy < \"$f\" || true) && " +
            "  notify-send -a 'YoRHa OS' 'CAPTURE SAVED' \"$f\"; " +
            "elif command -v hyprshot >/dev/null 2>&1; then hyprshot -m region; fi"
        ]
    }
    function takeScreenshot() {
        BarState.closeAll()
        screenshotDelayTimer.restart()
    }

    Process {
        id: recordProc
        command: [
            "sh", "-c",
            "mkdir -p \"$HOME/Videos\"; " +
            "f=\"$HOME/Videos/rec-$(date +%Y%m%d-%H%M%S).mp4\"; " +
            "wf-recorder -f \"$f\" && notify-send -a 'YoRHa OS' 'RECORDING SAVED' \"$f\""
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
            BarState.closeAll()
            AudioService.screenRecording = true
            recordProc.running = true
        }
    }

    // ───────────────────────── Lenovo Legion Controls ─────────────────────────
    property bool hasConservation: false
    property bool conservationMode: false
    property string conservationPath: ""
    property string legionPowerProfile: "power-saver"
    property int fan1Rpm: 0
    property int fan2Rpm: 0

    Process {
        id: readConservationProc
        command: ["sh", "-c", "for f in /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode; do [ -f \"$f\" ] && echo \"$f $(cat \"$f\" 2>/dev/null)\" && exit 0; done; echo \"NONE\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim()
                if (!s || s === "NONE") { root.hasConservation = false; return }
                const parts = s.split(/\s+/)
                if (parts.length >= 2) {
                    root.hasConservation = true
                    root.conservationPath = parts[0]
                    root.conservationMode = parts[1] === "1"
                }
            }
        }
    }
    Process {
        id: setConservationProc
        property string targetVal: "1"
        command: [
            "sh", "-c",
            "f=\"$1\"; v=\"$2\"; if [ -w \"$f\" ]; then printf '%s' \"$v\" > \"$f\"; else pkexec sh -c 'printf \"%s\" \"$2\" > \"$1\"' _ \"$f\" \"$v\"; fi",
            "sh", root.conservationPath, targetVal
        ]
        onExited: readConservationProc.running = true
    }
    function setConservation(enable) {
        if (!root.hasConservation || !root.conservationPath) return
        setConservationProc.targetVal = enable ? "1" : "0"
        setConservationProc.running = true
    }

    Process {
        id: readProfileProc
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim()
                if (p === "performance" || p === "balanced" || p === "power-saver") root.legionPowerProfile = p
            }
        }
    }
    Process {
        id: setProfileProc
        property string targetProfile: "balanced"
        command: ["powerprofilesctl", "set", targetProfile]
        onExited: readProfileProc.running = true
    }
    function setPowerProfile(p) {
        setProfileProc.targetProfile = p
        setProfileProc.running = true
    }
    function cyclePowerProfile() {
        if (legionPowerProfile === "power-saver") setPowerProfile("balanced")
        else if (legionPowerProfile === "balanced") setPowerProfile("performance")
        else setPowerProfile("power-saver")
    }
    readonly property string profileLabel:
        legionPowerProfile === "power-saver" ? "QUIET"
      : legionPowerProfile === "performance" ? "PERF" : "BAL"

    Process {
        id: fanRpmProc
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do if [ \"$(cat $h/name 2>/dev/null)\" = \"lenovo_wmi_other\" ]; then echo \"$(cat $h/fan1_input 2>/dev/null || echo 0) $(cat $h/fan2_input 2>/dev/null || echo 0)\"; exit; fi; done; echo \"0 0\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(/\s+/).map(Number)
                if (parts.length >= 2) { root.fan1Rpm = parts[0] || 0; root.fan2Rpm = parts[1] || 0 }
            }
        }
    }

    // ───────────────────────── OS Chip Presets (COMBAT / RECON) ─────────────────────────
    function applyCombatPreset() {
        NotificationCenter.dndEnabled = true
        BarState.setNoIdleLock(true)
        root.setNightLight(false)
        if (Style.enableLegion) root.setPowerProfile("performance")
    }
    function applyReconPreset() {
        NotificationCenter.dndEnabled = false
        BarState.setNoIdleLock(false)
        root.setNightLight(true)
        if (Style.enableLegion) root.setPowerProfile("power-saver")
    }

    function refreshAll() {
        if (!blReadProc.running) blReadProc.running = true
        if (!netStatusProc.running) netStatusProc.running = true
        if (root.networks.length === 0 && !listWifiProc.running) listWifiProc.running = true
        if (!nightLightCheckProc.running) nightLightCheckProc.running = true
        if (Style.enableLegion) {
            if (!readProfileProc.running) readProfileProc.running = true
            if (!readConservationProc.running) readConservationProc.running = true
            if (!fanRpmProc.running) fanRpmProc.running = true
        }
    }

    Connections {
        target: BarState
        function onActiveDrawerChanged() {
            if (BarState.activeDrawer === "ctrl") root.refreshAll()
        }
    }

    Component.onCompleted: refreshAll()

    // ───────────────────────── Top Navigation Tabs ─────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: Style.s(5)

        Repeater {
            model: [
                { id: "wifi",      icon: "\uf1eb", label: "NET"  },
                { id: "bluetooth", icon: "\uf293", label: "BT"   },
                { id: "actions",   icon: "\uf013", label: "CTRL" }
            ]
            delegate: Rectangle {
                id: tabBtn
                required property var modelData
                readonly property bool isActive: root.activeTab === modelData.id
                Layout.fillWidth: true
                Layout.preferredHeight: Style.s(28)
                color: Style.surfaceItem
                border.width: Style.borderWidth
                border.color: (isActive || tabMa.containsMouse) ? Style.fgPrimary : Style.borderSubtle
                clip: true

                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: tabBtn.isActive ? parent.width : (tabMa.containsMouse ? parent.width : 0)
                    color: tabBtn.isActive ? Style.accentSweep : Style.surfaceHover
                    Behavior on width { NumberAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: Style.s(6)
                    Text {
                        text: tabBtn.modelData.icon
                        color: tabBtn.isActive ? Style.fgInverted : Style.fgPrimary
                        font { family: Style.iconFont; pixelSize: Style.s(11) }
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: tabBtn.modelData.label
                        color: tabBtn.isActive ? Style.fgInverted : Style.fgPrimary
                        font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingHeader }
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: tabMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activeTab = tabBtn.modelData.id
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.borderWidth
        color: Style.borderNormal
    }

    // ── TAB 1: WI-FI ──
    ColumnLayout {
        visible: root.activeTab === "wifi"
        Layout.fillWidth: true
        spacing: Style.s(8)

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "[ NETWORK // SCAN ]"
                color: Style.fgMuted
                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingHeader }
                Layout.fillWidth: true
            }
            IconButton {
                framed: true
                implicitWidth: Style.s(26); implicitHeight: Style.s(22)
                text: "\uf021"; size: Style.s(11)
                color: root.wifiScanning ? Style.green : Style.fgPrimary
                onClicked: root.scanWifi()
            }
        }

        ListView {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.s(280)
            clip: true
            spacing: Style.s(4)
            model: root.networks

            delegate: Column {
                id: netItem
                required property var modelData
                width: ListView.view.width
                spacing: Style.s(3)

                Rectangle {
                    width: parent.width
                    height: Style.s(34)
                    color: netItem.modelData.active ? Style.surfaceActiveTint
                         : (netMa.containsMouse ? Style.surfaceHover : Style.surfaceItem)
                    border.width: Style.borderWidth
                    border.color: netItem.modelData.active ? Style.fgPrimary
                                : (netMa.containsMouse ? Style.borderNormal : Style.borderSubtle)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(8)
                        spacing: Style.s(8)

                        SignalBars {
                            signalPercent: netItem.modelData.signal
                            activeColor: netItem.modelData.active ? Style.green : Style.fgPrimary
                            inactiveColor: Style.track
                            maxBarHeight: Style.s(10)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: netItem.modelData.ssid
                            color: netItem.modelData.active ? Style.green : Style.fgPrimary
                            font { family: netItem.modelData.active ? Style.fontHeader : Style.font; pixelSize: Style.s(11) }
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: root.savedSsids.indexOf(netItem.modelData.ssid) >= 0
                            text: "SAVED"
                            color: Style.fgMuted
                            font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel }
                        }
                        Text {
                            visible: netItem.modelData.secure
                            text: "\uf023"
                            color: Style.fgMuted
                            font { family: Style.iconFont; pixelSize: Style.s(10) }
                        }
                    }

                    MouseArea {
                        id: netMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (netItem.modelData.active) return
                            if (root.pendingSsid === netItem.modelData.ssid) root.pendingSsid = ""
                            else { root.pendingSsid = ""; root.connectToWifi(netItem.modelData.ssid, "") }
                        }
                    }
                }

                Rectangle {
                    visible: root.pendingSsid === netItem.modelData.ssid
                    width: parent.width
                    height: Style.s(32)
                    color: Style.surfaceInput
                    border.width: Style.borderWidth
                    border.color: Style.fgPrimary
                    onVisibleChanged: if (visible) focusTimer.restart()
                    Timer { id: focusTimer; interval: 80; onTriggered: pwInput.forceActiveFocus() }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(6)
                        TextInput {
                            id: pwInput
                            Layout.fillWidth: true
                            echoMode: TextInput.Password
                            color: Style.fgPrimary
                            font { family: Style.font; pixelSize: Style.s(11) }
                            selectByMouse: true
                            onAccepted: root.connectToWifi(netItem.modelData.ssid, text)
                            Keys.onEscapePressed: root.pendingSsid = ""
                            Text {
                                visible: parent.text === ""
                                text: "ENTER PASSKEY..."
                                color: Style.fgMuted
                                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingLabel }
                            }
                        }
                        IconButton {
                            text: "\uf00c"; size: Style.s(12); color: Style.green
                            onClicked: root.connectToWifi(netItem.modelData.ssid, pwInput.text)
                        }
                    }
                }
            }
        }

        Text {
            visible: root.wifiMessage !== ""
            text: root.wifiMessage
            color: Style.orange
            font { family: Style.fontHeader; pixelSize: Style.s(10) }
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    // ── TAB 2: BLUETOOTH ──
    ColumnLayout {
        visible: root.activeTab === "bluetooth"
        Layout.fillWidth: true
        spacing: Style.s(8)

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: !root.btEnabled ? "[ BLUETOOTH // OFFLINE ]"
                    : (root.btScanning ? "[ BLUETOOTH // SCANNING ]" : "[ BLUETOOTH // UNITS ]")
                color: Style.fgMuted
                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingHeader }
                Layout.fillWidth: true
            }
            IconButton {
                visible: root.btEnabled
                framed: true
                implicitWidth: Style.s(26); implicitHeight: Style.s(22)
                text: "\uf002"; size: Style.s(11)
                color: root.btScanning ? Style.green : Style.fgPrimary
                onClicked: root.toggleBtScan()
            }
        }

        ListView {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.s(280)
            clip: true
            spacing: Style.s(4)
            model: root.btScanning ? root.discoveredBtDevices : root.connectedBtDevices.concat(root.pairedBtDevices)

            delegate: Rectangle {
                id: btItem
                required property var modelData
                width: ListView.view.width
                height: Style.s(38)
                color: modelData.connected ? Style.surfaceActiveTint
                     : (btMa.containsMouse ? Style.surfaceHover : Style.surfaceItem)
                border.width: Style.borderWidth
                border.color: modelData.connected ? Style.fgPrimary
                            : (btMa.containsMouse ? Style.borderNormal : Style.borderSubtle)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(8)
                    spacing: Style.s(10)

                    Text {
                        text: "\uf293"
                        color: btItem.modelData.connected ? Style.blue : Style.fgMuted
                        font { family: Style.iconFont; pixelSize: Style.s(13) }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: btItem.modelData.name || btItem.modelData.address
                            color: btItem.modelData.connected ? Style.fgPrimary : Style.fgSecondary
                            font { family: btItem.modelData.connected ? Style.fontHeader : Style.font; pixelSize: Style.s(11) }
                            elide: Text.ElideRight
                        }
                        Text {
                            text: btItem.modelData.connected ? "LINKED" : (btItem.modelData.paired ? "PAIRED" : "DETECTED")
                            color: btItem.modelData.connected ? Style.blue : Style.fgMuted
                            font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel }
                        }
                    }
                    Text {
                        visible: btItem.modelData.batteryAvailable
                        text: Math.round(btItem.modelData.battery * 100) + "%"
                        color: Style.fgMuted
                        font { family: Style.fontHeader; pixelSize: Style.s(10) }
                    }
                }

                MouseArea {
                    id: btMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.connectBtDevice(btItem.modelData)
                }
            }
        }
    }

    // ── TAB 3: CONTROLS & OS CHIP PRESETS ──
    ColumnLayout {
        visible: root.activeTab === "actions"
        Layout.fillWidth: true
        spacing: Style.s(9)

        // OS Chip Presets (COMBAT / RECON / THEME)
        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(6)

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Style.s(28)
                color: combatMa.containsMouse ? Style.accentSweep : Style.surfaceItem
                border.width: Style.borderWidth
                border.color: combatMa.containsMouse ? Style.fgPrimary : Style.borderNormal
                Text {
                    anchors.centerIn: parent
                    text: "■ COMBAT"
                    color: combatMa.containsMouse ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingHeader }
                }
                MouseArea {
                    id: combatMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.applyCombatPreset()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Style.s(28)
                color: reconMa.containsMouse ? Style.accentSweep : Style.surfaceItem
                border.width: Style.borderWidth
                border.color: reconMa.containsMouse ? Style.fgPrimary : Style.borderNormal
                Text {
                    anchors.centerIn: parent
                    text: "■ RECON"
                    color: reconMa.containsMouse ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingHeader }
                }
                MouseArea {
                    id: reconMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.applyReconPreset()
                }
            }

            Rectangle {
                Layout.preferredWidth: Style.s(76)
                Layout.preferredHeight: Style.s(28)
                color: themeMa.containsMouse ? Style.accentSweep : Style.surfaceItem
                border.width: Style.borderWidth
                border.color: themeMa.containsMouse ? Style.fgPrimary : Style.borderNormal
                Text {
                    anchors.centerIn: parent
                    text: Style.darkMode ? "BEIGE" : "DARK"
                    color: themeMa.containsMouse ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingHeader }
                }
                MouseArea {
                    id: themeMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Style.darkMode = !Style.darkMode
                }
            }
        }

        // Row 1: 4 Primary Tactical Tiles
        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(6)

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(50)
                color: root.wifiConnected ? Style.fgPrimary : Style.surfaceItem
                border.width: Style.borderWidth; border.color: root.wifiConnected ? Style.fgPrimary : Style.borderNormal
                Column {
                    anchors.centerIn: parent; spacing: Style.s(3)
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "\uf1eb"; color: root.wifiConnected ? Style.fgInverted : Style.fgPrimary; font { family: Style.iconFont; pixelSize: Style.s(13) } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "WI-FI"; color: root.wifiConnected ? Style.fgInverted : Style.fgMuted; font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel } }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: { toggleWifiPowerProc.turnOn = !root.wifiConnected; toggleWifiPowerProc.running = true }
                }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(50)
                color: root.btEnabled ? Style.fgPrimary : Style.surfaceItem
                border.width: Style.borderWidth; border.color: root.btEnabled ? Style.fgPrimary : Style.borderNormal
                Column {
                    anchors.centerIn: parent; spacing: Style.s(3)
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "\uf293"; color: root.btEnabled ? Style.fgInverted : Style.fgPrimary; font { family: Style.iconFont; pixelSize: Style.s(13) } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "BT"; color: root.btEnabled ? Style.fgInverted : Style.fgMuted; font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel } }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: root.setBtPower(!root.btEnabled)
                }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(50)
                color: root.dndEnabled ? Style.orange : Style.surfaceItem
                border.width: Style.borderWidth; border.color: root.dndEnabled ? Style.orange : Style.borderNormal
                Column {
                    anchors.centerIn: parent; spacing: Style.s(3)
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "\uf1f6"; color: root.dndEnabled ? Style.fgInverted : Style.fgPrimary; font { family: Style.iconFont; pixelSize: Style.s(13) } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "SILENT"; color: root.dndEnabled ? Style.fgInverted : Style.fgMuted; font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel } }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleDnd()
                }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(50)
                color: pwrMa.containsMouse ? Style.red : Style.surfaceItem
                border.width: Style.borderWidth; border.color: pwrMa.containsMouse ? Style.red : Style.borderNormal
                Column {
                    anchors.centerIn: parent; spacing: Style.s(3)
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "\uf011"; color: pwrMa.containsMouse ? Style.fgPrimary : Style.red; font { family: Style.iconFont; pixelSize: Style.s(13) } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "POWER"; color: pwrMa.containsMouse ? Style.fgPrimary : Style.fgMuted; font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel } }
                }
                MouseArea {
                    id: pwrMa
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: BarState.togglePowerOverlay()
                }
            }
        }

        // Row 2: 4 Utility Toggles
        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(6)

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(32)
                color: AudioService.micMuted ? Style.surfaceAlertTint : (AudioService.micInUse ? Style.surfaceActiveTint : Style.surfaceItem)
                border.width: Style.borderWidth; border.color: AudioService.micMuted ? Style.red : (AudioService.micInUse ? Style.orange : Style.borderSubtle)
                Text { anchors.centerIn: parent; text: AudioService.micMuted ? "\uf131" : "\uf130"; color: AudioService.micMuted ? Style.red : (AudioService.micInUse ? Style.orange : Style.fgPrimary); font { family: Style.iconFont; pixelSize: Style.s(12) } }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: AudioService.toggleMicMute() }
            }

            // No Idle-Lock (pauses hypridle + systemd-inhibit)
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(32)
                color: BarState.noIdleLock ? Style.orange : Style.surfaceItem
                border.width: Style.borderWidth; border.color: BarState.noIdleLock ? Style.orange : Style.borderSubtle
                Row {
                    anchors.centerIn: parent; spacing: Style.s(4)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: BarState.noIdleLock ? "\uf09c" : "\uf0f4"
                        color: BarState.noIdleLock ? Style.fgInverted : Style.fgPrimary
                        font { family: Style.iconFont; pixelSize: Style.s(11) }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "IDLE"
                        color: BarState.noIdleLock ? Style.fgInverted : Style.fgMuted
                        font { family: Style.fontHeader; pixelSize: Style.s(8); letterSpacing: Style.trackingBody }
                    }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: BarState.toggleNoIdleLock() }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(32)
                color: root.nightLightActive ? Style.surfaceActiveTint : Style.surfaceItem
                border.width: Style.borderWidth; border.color: root.nightLightActive ? Style.orange : Style.borderSubtle
                Text { anchors.centerIn: parent; text: "\uf186"; color: root.nightLightActive ? Style.orange : Style.fgPrimary; font { family: Style.iconFont; pixelSize: Style.s(12) } }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setNightLight(!root.nightLightActive) }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(32)
                color: AudioService.screenRecording ? Style.surfaceAlertTint : Style.surfaceItem
                border.width: Style.borderWidth; border.color: AudioService.screenRecording ? Style.red : Style.borderSubtle
                Text { anchors.centerIn: parent; text: AudioService.screenRecording ? "\uf04d" : "\uf030"; color: AudioService.screenRecording ? Style.red : Style.fgPrimary; font { family: Style.iconFont; pixelSize: Style.s(12) } }
                MouseArea {
                    anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton || AudioService.screenRecording) root.toggleRecording()
                        else root.takeScreenshot()
                    }
                }
            }
        }

        // Display & Audio Sliders
        SliderCapsule {
            Layout.fillWidth: true; implicitHeight: Style.s(30)
            value: root.brightness; icon: "\uf185"
            onMoved: val => root.setBrightness(val)
        }
        SliderCapsule {
            Layout.fillWidth: true; implicitHeight: Style.s(30)
            value: root.audioMuted ? 0 : root.audioVolume; icon: root.volumeIcon()
            onMoved: val => root.setVolume(val)
            onIconClicked: root.toggleMute()
        }

        // Audio Output Picker
        Rectangle {
            Layout.fillWidth: true; implicitHeight: Style.s(28)
            color: outMa.containsMouse ? Style.surfaceHover : Style.surfaceItem
            border.width: Style.borderWidth; border.color: root.audioPickerOpen ? Style.fgPrimary : Style.borderSubtle
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: Style.s(9); anchors.rightMargin: Style.s(9); spacing: Style.s(8)
                Text { text: "\uf025"; color: Style.fgMuted; font { family: Style.iconFont; pixelSize: Style.s(11) } }
                Text { Layout.fillWidth: true; text: AudioService.sinkDisplayName(root.sink); color: Style.fgPrimary; elide: Text.ElideRight; font { family: Style.font; pixelSize: Style.s(11) } }
                Text { text: root.audioPickerOpen ? "\uf077" : "\uf078"; color: Style.fgMuted; font { family: Style.iconFont; pixelSize: Style.s(9) } }
            }
            MouseArea { id: outMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.audioPickerOpen = !root.audioPickerOpen }
        }

        Rectangle {
            visible: root.audioPickerOpen
            Layout.fillWidth: true; Layout.preferredHeight: Style.s(90)
            color: Style.surfaceInput; border.width: Style.borderWidth; border.color: Style.borderNormal; clip: true
            ListView {
                anchors.fill: parent; anchors.margins: Style.s(4); spacing: Style.s(2); clip: true
                model: AudioService.outputSinks
                delegate: Rectangle {
                    id: sRow
                    required property var modelData
                    readonly property bool isCurrent: root.sink && modelData && root.sink.id === modelData.id
                    width: ListView.view.width; height: Style.s(26)
                    color: isCurrent ? Style.accentSweep : (sMa.containsMouse ? Style.surfaceHover : "transparent")
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(8)
                        Text { Layout.fillWidth: true; text: AudioService.sinkDisplayName(sRow.modelData); color: sRow.isCurrent ? Style.fgInverted : Style.fgPrimary; elide: Text.ElideRight; font { family: sRow.isCurrent ? Style.fontHeader : Style.font; pixelSize: Style.s(11) } }
                        Text { visible: sRow.isCurrent; text: "\uf00c"; color: Style.fgInverted; font { family: Style.iconFont; pixelSize: Style.s(10) } }
                    }
                    MouseArea { id: sMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { AudioService.selectOutputSink(sRow.modelData); root.audioPickerOpen = false } }
                }
            }
        }

        // Legion Unit Control
        YorhaHeader {
            visible: Style.enableLegion
            Layout.fillWidth: true
            title: "[ LEGION // UNIT ]"
        }

        RowLayout {
            visible: Style.enableLegion
            Layout.fillWidth: true
            spacing: Style.s(6)

            Rectangle {
                Layout.preferredWidth: Style.s(60); Layout.preferredHeight: Style.s(50)
                color: root.legionPowerProfile === "performance" ? Style.red : (root.legionPowerProfile === "balanced" ? Style.fgPrimary : Style.surfaceItem)
                border.width: Style.borderWidth; border.color: root.legionPowerProfile === "performance" ? Style.red : (root.legionPowerProfile === "power-saver" ? Style.blue : Style.fgPrimary)
                Column {
                    anchors.centerIn: parent; spacing: Style.s(3)
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "\uf0e7"; color: root.legionPowerProfile === "balanced" ? Style.fgInverted : (root.legionPowerProfile === "performance" ? Style.fgPrimary : Style.blue); font { family: Style.iconFont; pixelSize: Style.s(13) } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.profileLabel; color: root.legionPowerProfile === "balanced" ? Style.fgInverted : Style.fgPrimary; font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel } }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.cyclePowerProfile() }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: Style.s(50)
                color: Style.surfaceItem; border.width: Style.borderWidth; border.color: Style.borderSubtle
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: Style.s(10); anchors.rightMargin: Style.s(10); spacing: Style.s(8)
                    Text { text: String.fromCodePoint(0xF0210); color: (root.fan1Rpm > 0 || root.fan2Rpm > 0) ? Style.green : Style.fgMuted; font { family: Style.iconFont; pixelSize: Style.s(15) } }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: Style.s(2)
                        Text { text: "THERMAL FANS"; color: Style.fgMuted; font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel } }
                        Text { text: (root.fan1Rpm === 0 && root.fan2Rpm === 0) ? "0 RPM // SILENT" : (root.fan1Rpm + " / " + root.fan2Rpm + " RPM"); color: Style.fgPrimary; font { family: Style.fontHeader; pixelSize: Style.s(11) } }
                    }
                }
            }

            Rectangle {
                visible: root.hasConservation
                Layout.preferredWidth: Style.s(56); Layout.preferredHeight: Style.s(50)
                color: root.conservationMode ? Style.green : Style.surfaceItem
                border.width: Style.borderWidth; border.color: root.conservationMode ? Style.green : Style.borderNormal
                Column {
                    anchors.centerIn: parent; spacing: Style.s(3)
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "\uf242"; color: root.conservationMode ? Style.fgInverted : Style.fgPrimary; font { family: Style.iconFont; pixelSize: Style.s(12) } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "80%"; color: root.conservationMode ? Style.fgInverted : Style.fgMuted; font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel } }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setConservation(!root.conservationMode) }
            }
        }
    }
}
