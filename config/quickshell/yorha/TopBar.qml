import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

// Full-Width YoRHa OS Tactical Top Bar.
// Left:  [ YoRHa ] power trigger | Workspace Strip | Active Window & Submap badge
// Center: Inline Notification Banner / OSD / Clock + Date + Mission Timer + Media chip
// Right: TrayStrip | Telemetry chip | Clipboard | Comm log | Net/BT Controls chip
PanelWindow {
    id: win
    required property var modelData
    screen: modelData

    anchors { top: true; left: true; right: true }
    implicitHeight: Style.barH
    exclusiveZone: Style.barH
    color: "transparent"
    WlrLayershell.namespace: "yorha-top-bar"
    WlrLayershell.layer: WlrLayer.Top

    // ───────────────────────── Live Data Bindings ─────────────────────────
    SystemClock { id: clock; precision: SystemClock.Seconds }

    readonly property MprisPlayer player: {
        const ps = Mpris.players.values
        return ps.find(p => p.isPlaying) ?? ps[0] ?? null
    }
    readonly property bool playing: player?.isPlaying ?? false

    readonly property PwNode sink: AudioService.defaultSink
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false

    property real brightness: 0
    property string osd: "" // "", "volume", "brightness"
    property bool ready: false

    Timer { interval: 1500; running: true; onTriggered: win.ready = true }
    Timer { id: osdTimer; interval: 1600; onTriggered: win.osd = "" }

    function showOsd(kind) {
        if (!ready) return
        osd = kind
        osdTimer.restart()
    }

    Connections {
        target: win.sink?.audio ?? null
        function onVolumeChanged() { win.showOsd("volume") }
        function onMutedChanged() { win.showOsd("volume") }
    }

    Process {
        id: blPoll
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do [ -d \"$d\" ] || continue; c=$(cat \"$d/brightness\" 2>/dev/null || echo 0); m=$(cat \"$d/max_brightness\" 2>/dev/null || echo 1); if [ \"$c\" -gt 0 ]; then awk -v c=\"$c\" -v m=\"$m\" 'BEGIN { print c / m }'; exit; fi; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const val = parseFloat(text.trim())
                if (!isNaN(val)) {
                    const clamped = Math.max(0, Math.min(1, val))
                    if (Math.abs(clamped - win.brightness) > 0.005) {
                        win.brightness = clamped
                        win.showOsd("brightness")
                    }
                }
            }
        }
    }
    Timer {
        interval: 250; repeat: true; running: true; triggeredOnStart: true
        onTriggered: if (!blPoll.running) blPoll.running = true
    }

    // Quick Network + BT status for right chip
    property string ethStatus: "disconnected"
    property string wifiSsid: ""
    property int wifiSignal: 0
    property bool wifiConnected: false

    Process {
        id: netPoll
        command: ["sh", "-c", "eth=$(nmcli -t -f TYPE,STATE dev status | grep '^ethernet:connected'); if [ -n \"$eth\" ]; then echo \"ETH\"; else nmcli -t -f active,ssid,signal dev wifi | grep '^yes:' | head -1; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.trim()
                if (line === "ETH") {
                    win.ethStatus = "connected"; win.wifiConnected = false
                } else if (line.startsWith("yes:")) {
                    win.ethStatus = "disconnected"; win.wifiConnected = true
                    const parts = line.split(":")
                    win.wifiSsid = parts[1] || ""
                    win.wifiSignal = parseInt(parts[2]) || 0
                } else {
                    win.ethStatus = "disconnected"; win.wifiConnected = false
                    win.wifiSsid = ""; win.wifiSignal = 0
                }
            }
        }
    }
    Timer {
        interval: 4000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: if (!netPoll.running) netPoll.running = true
    }

    readonly property var connectedBt: Bluetooth.devices.values.filter(d => d.connected)
    readonly property bool hasBanner: NotificationCenter.isBannerActive && NotificationCenter.currentBanner !== null

    function volIcon() {
        if (muted || volume <= 0) return String.fromCodePoint(0xF0581)
        return volume < 0.5 ? "\uf027" : "\uf028"
    }

    // ───────────────────────── Bar Chrome ─────────────────────────
    Rectangle {
        id: barBg
        anchors.fill: parent
        color: Style.bg

        Behavior on color { ColorAnimation { duration: Style.animTransition } }

        // Crisp bottom tactical rule
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Style.borderWidth
            color: Style.borderNormal
        }

        // ═══════════════ LEFT ZONE: EMBLEM + WORKSPACES + ACTIVE WINDOW ═══════════════
        Row {
            id: leftZone
            anchors {
                left: parent.left
                leftMargin: Style.s(10)
                verticalCenter: parent.verticalCenter
            }
            spacing: Style.s(8)

            // YoRHa Emblem / Power Overlay Trigger
            Rectangle {
                id: emblemBtn
                anchors.verticalCenter: parent.verticalCenter
                width: emblemRow.implicitWidth + Style.s(14)
                height: Style.s(24)
                color: BarState.powerOverlayOpen ? Style.accentSweep : Style.surfaceItem
                border.width: Style.borderWidth
                border.color: (BarState.powerOverlayOpen || emblemMa.containsMouse) ? Style.fgPrimary : Style.borderNormal
                clip: true

                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: (BarState.powerOverlayOpen || emblemMa.containsMouse) ? parent.width : 0
                    color: Style.accentSweep
                    Behavior on width { NumberAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }
                }

                Row {
                    id: emblemRow
                    anchors.centerIn: parent
                    spacing: Style.s(6)
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.s(6); height: Style.s(6)
                        color: (BarState.powerOverlayOpen || emblemMa.containsMouse) ? Style.fgInverted : Style.fgPrimary
                    }
                    TerminalText {
                        anchors.verticalCenter: parent.verticalCenter
                        fullText: "YoRHa"
                        shown: true
                        delay: 60
                        charInterval: 26
                        fontSize: Style.s(10)
                        letterSpacing: Style.trackingHeader
                        textColor: (BarState.powerOverlayOpen || emblemMa.containsMouse) ? Style.fgInverted : Style.fgPrimary
                    }
                }

                MouseArea {
                    id: emblemMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BarState.togglePowerOverlay()
                }
            }

            // Always-Visible Workspace Strip (click to focus, scroll to cycle)
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: wsRow.implicitWidth
                height: Style.s(24)

                Row {
                    id: wsRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.s(3)

                    Repeater {
                        model: Compositor.workspaceList
                        delegate: Rectangle {
                            id: wsCell
                            required property int modelData
                            readonly property bool isActive: modelData === Compositor.focusedWorkspaceId
                            readonly property bool isOcc: Compositor.isOccupied(modelData)

                            width: isActive ? Style.s(30) : Style.s(22)
                            height: Style.s(22)
                            color: isActive ? Style.fgPrimary
                                 : wsMa.containsMouse ? Style.surfaceHover
                                 : isOcc ? Style.surfaceItem : "transparent"
                            border.width: Style.borderWidth
                            border.color: isActive ? Style.fgPrimary
                                        : isOcc ? Style.borderNormal : Style.borderSubtle

                            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: Style.animSweep } }

                            Text {
                                anchors.centerIn: parent
                                text: String(wsCell.modelData).padStart(2, "0")
                                color: wsCell.isActive ? Style.fgInverted
                                     : wsCell.isOcc ? Style.fgPrimary : Style.fgMuted
                                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
                            }

                            // Small occupied pip on top-right corner when inactive
                            Rectangle {
                                visible: wsCell.isOcc && !wsCell.isActive
                                width: Style.s(3); height: Style.s(3)
                                anchors { top: parent.top; right: parent.right; margins: Style.s(2) }
                                color: Style.fgPrimary
                            }

                            MouseArea {
                                id: wsMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Compositor.focusWorkspace(wsCell.modelData)
                                onWheel: w => {
                                    const list = Compositor.workspaceList
                                    const idx = list.indexOf(Compositor.focusedWorkspaceId)
                                    if (idx < 0) return
                                    const next = w.angleDelta.y > 0 ? idx - 1 : idx + 1
                                    if (next >= 0 && next < list.length) Compositor.focusWorkspace(list[next])
                                }
                            }
                        }
                    }
                }
            }

            // Hyprland Submap Alert Badge (only shown when inside a submap like RESIZE)
            Rectangle {
                visible: BarState.activeSubmap !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: submapTxt.implicitWidth + Style.s(14)
                height: Style.s(22)
                color: Style.red
                border.width: Style.borderWidth
                border.color: Style.fgPrimary

                Text {
                    id: submapTxt
                    anchors.centerIn: parent
                    text: "SUBMAP // " + BarState.activeSubmap.toUpperCase()
                    color: Style.fgPrimary
                    font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingHeader }
                }
            }

            // Active Window Tag
            Row {
                visible: BarState.activeWindowClass !== ""
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.s(6)

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.borderWidth; height: Style.s(14)
                    color: Style.borderSubtle
                }

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(activeWinTerm.implicitWidth, Style.s(160))
                    height: activeWinTerm.implicitHeight
                    clip: true

                    TerminalText {
                        id: activeWinTerm
                        anchors.verticalCenter: parent.verticalCenter
                        fullText: BarState.activeWindowClass.toUpperCase()
                        shown: BarState.activeWindowClass !== ""
                        charInterval: 16
                        fontSize: Style.s(10)
                        letterSpacing: Style.trackingLabel
                        textColor: Style.fgMuted
                    }
                }
            }
        }

        // ═══════════════ CENTER ZONE: OSD / NOTIF BANNER / CLOCK + TIMER + MEDIA ═══════════════
        Item {
            id: centerZone
            anchors.centerIn: parent
            height: Style.s(26)
            width: Math.min(Style.s(520), parent.width - leftZone.width - rightZone.width - Style.s(48))

            // 1. Inline Volume / Brightness OSD
            Rectangle {
                visible: win.osd !== ""
                anchors.centerIn: parent
                width: Style.s(260)
                height: Style.s(24)
                color: Style.surfaceItem
                border.width: Style.borderWidth
                border.color: Style.fgPrimary

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(8)
                    spacing: Style.s(8)

                    Text {
                        text: win.osd === "volume" ? win.volIcon() : "\uf185"
                        color: Style.fgPrimary
                        font { family: Style.iconFont; pixelSize: Style.s(12) }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        height: Style.s(6)
                        color: Style.track
                        Rectangle {
                            height: parent.height
                            width: parent.width * (win.osd === "volume" ? Math.min(1, win.muted ? 0 : win.volume) : win.brightness)
                            color: Style.fgPrimary
                            Behavior on width { NumberAnimation { duration: 90 } }
                        }
                    }
                    Text {
                        text: win.osd === "volume"
                              ? (win.muted ? "MUTE" : Math.round(win.volume * 100) + "%")
                              : (Math.round(win.brightness * 100) + "%")
                        color: Style.fgPrimary
                        font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingLabel }
                    }
                }
            }

            // 2. Inline Incoming Notification Banner (2-stage + marquee scroll like original Island)
            Rectangle {
                id: notifBanner
                visible: win.osd === "" && win.hasBanner
                anchors.centerIn: parent
                width: Math.min(parent.width, Style.s(380))
                height: Style.s(24)
                color: Style.surfaceItem
                border.width: Style.borderWidth
                border.color: Style.orange
                clip: true

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.s(7); anchors.rightMargin: Style.s(8)
                    spacing: Style.s(8)

                    // App icon or fallback bell
                    Item {
                        Layout.preferredWidth: Style.s(16)
                        Layout.preferredHeight: Style.s(16)
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            id: bannerIcon
                            anchors.fill: parent
                            source: NotificationCenter.currentBanner?.image || NotificationCenter.currentBanner?.appIcon || ""
                            fillMode: Image.PreserveAspectFit
                            visible: status === Image.Ready
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: bannerIcon.status !== Image.Ready
                            text: "\uf0f3"
                            color: Style.orange
                            font { family: Style.iconFont; pixelSize: Style.s(11) }
                        }
                    }

                    // Stage 0: Terminal typewriter "INCOMING COMM" + App Name
                    RowLayout {
                        visible: NotificationCenter.bannerStage === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: Style.s(6)

                        TerminalText {
                            Layout.fillWidth: true
                            fullText: "INCOMING COMM"
                            shown: notifBanner.visible && NotificationCenter.bannerStage === 0
                            charInterval: 18
                            fontSize: Style.s(10)
                            letterSpacing: Style.trackingHeader
                            textColor: Style.fgPrimary
                        }
                        Text {
                            text: (NotificationCenter.currentBanner?.appName || "").toUpperCase()
                            color: Style.orange
                            font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel }
                        }
                    }

                    // Stage 1: Summary // Body with smooth marquee scroll
                    Item {
                        id: marqueeClip
                        visible: NotificationCenter.bannerStage === 1
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        Row {
                            id: marqueeRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Style.s(7)

                            Text {
                                text: NotificationCenter.currentBanner?.summary || ""
                                color: Style.fgPrimary
                                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                visible: (NotificationCenter.currentBanner?.body || "") !== ""
                                text: "//"
                                color: Style.fgMuted
                                font { family: Style.fontHeader; pixelSize: Style.s(9) }
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                visible: (NotificationCenter.currentBanner?.body || "") !== ""
                                text: NotificationCenter.currentBanner?.body || ""
                                color: Style.fgMuted
                                font { family: Style.font; pixelSize: Style.s(10) }
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            NumberAnimation on x {
                                running: notifBanner.visible && NotificationCenter.bannerStage === 1 && marqueeRow.width > marqueeClip.width
                                from: 0
                                to: -(marqueeRow.width - marqueeClip.width + Style.s(10))
                                duration: Math.max(2400, marqueeRow.width * 18)
                                loops: 1
                                easing.type: Easing.Linear
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BarState.openDrawer("notif")
                }
            }

            // 3. Normal Center Strip: Clock (+ live status pips) + Media Chip
            Row {
                visible: win.osd === "" && !win.hasBanner
                anchors.centerIn: parent
                spacing: Style.s(6)

                // Clock + Date + Live Pips Button (opens merged STATUS / COMM Drawer)
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: clockRow.implicitWidth + Style.s(16)
                    height: Style.s(24)
                    color: BarState.activeDrawer === "dash" ? Style.accentSweep
                         : (clockMa.containsMouse ? Style.surfaceHover : Style.surfaceItem)
                    border.width: Style.borderWidth
                    border.color: (BarState.activeDrawer === "dash" || clockMa.containsMouse) ? Style.fgPrimary : Style.borderSubtle

                    Behavior on color { ColorAnimation { duration: Style.animSweep } }

                    Row {
                        id: clockRow
                        anchors.centerIn: parent
                        spacing: Style.s(7)

                        Rectangle {
                            visible: AudioService.screenRecording
                            anchors.verticalCenter: parent.verticalCenter
                            width: Style.s(6); height: Style.s(6)
                            color: Style.red
                        }
                        Rectangle {
                            visible: AudioService.micInUse
                            anchors.verticalCenter: parent.verticalCenter
                            width: Style.s(6); height: Style.s(6)
                            color: Style.orange
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Qt.formatDateTime(clock.date, "HH:mm:ss")
                            color: BarState.activeDrawer === "dash" ? Style.fgInverted : Style.fgPrimary
                            font { family: Style.fontHeader; pixelSize: Style.s(11); letterSpacing: Style.trackingHeader }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "//"
                            color: BarState.activeDrawer === "dash" ? Style.fgInverted : Style.fgMuted
                            font { family: Style.fontHeader; pixelSize: Style.s(10) }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Qt.formatDateTime(clock.date, "ddd dd MMM").toUpperCase()
                            color: BarState.activeDrawer === "dash" ? Style.fgInverted : Style.fgMuted
                            font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingLabel }
                        }
                        Text {
                            visible: NotificationCenter.dndEnabled
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\uf1f6"
                            color: BarState.activeDrawer === "dash" ? Style.fgInverted : Style.orange
                            font { family: Style.iconFont; pixelSize: Style.s(10) }
                        }
                    }

                    MouseArea {
                        id: clockMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BarState.toggleDrawer("dash")
                    }
                }

                // Compact Media Chip (visible whenever an MPRIS player exists)
                Rectangle {
                    visible: win.player !== null
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(Style.s(200), mediaRow.implicitWidth + Style.s(14))
                    height: Style.s(24)
                    color: BarState.activeDrawer === "media" ? Style.accentSweep
                         : (mediaMa.containsMouse ? Style.surfaceHover : Style.surfaceItem)
                    border.width: Style.borderWidth
                    border.color: (BarState.activeDrawer === "media" || mediaMa.containsMouse) ? Style.fgPrimary : Style.borderSubtle
                    clip: true

                    Behavior on color { ColorAnimation { duration: Style.animSweep } }

                    Row {
                        id: mediaRow
                        anchors.centerIn: parent
                        spacing: Style.s(6)

                        Waveform {
                            anchors.verticalCenter: parent.verticalCenter
                            playing: win.playing
                            color: BarState.activeDrawer === "media" ? Style.fgInverted : Style.fgPrimary
                            bars: 4
                            maxH: Style.s(11)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.player?.trackTitle || "AUDIO"
                            color: BarState.activeDrawer === "media" ? Style.fgInverted : Style.fgPrimary
                            font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth, Style.s(145))
                        }
                    }

                    MouseArea {
                        id: mediaMa
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: m => {
                            if (m.button === Qt.MiddleButton) win.player?.togglePlaying()
                            else if (m.button === Qt.RightButton && win.sink) win.sink.audio.muted = !win.muted
                            else BarState.toggleDrawer("media")
                        }
                        onWheel: w => {
                            if (!win.sink?.audio) return
                            const step = w.angleDelta.y > 0 ? 0.05 : -0.05
                            win.sink.audio.volume = Math.max(0, Math.min(1.5, win.volume + step))
                        }
                    }
                }
            }
        }

        // ═══════════════ RIGHT ZONE: TRAY | TELEMETRY | CLIP | COMM | CTRL ═══════════════
        Row {
            id: rightZone
            anchors {
                right: parent.right
                rightMargin: Style.s(10)
                verticalCenter: parent.verticalCenter
            }
            spacing: Style.s(6)

            // Inline System Tray
            TrayStrip {
                anchors.verticalCenter: parent.verticalCenter
            }

            // No-IdleLock Quick Toggle Chip (click directly on bar to toggle)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: idleChipRow.implicitWidth + Style.s(12)
                height: Style.s(24)
                color: BarState.noIdleLock ? Style.orange
                     : (idleChipMa.containsMouse ? Style.surfaceHover : Style.surfaceItem)
                border.width: Style.borderWidth
                border.color: BarState.noIdleLock ? Style.orange
                            : (idleChipMa.containsMouse ? Style.fgPrimary : Style.borderSubtle)

                Behavior on color { ColorAnimation { duration: Style.animSweep } }

                Row {
                    id: idleChipRow
                    anchors.centerIn: parent
                    spacing: Style.s(5)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: BarState.noIdleLock ? "\uf09c" : "\uf0f4"
                        color: BarState.noIdleLock ? Style.fgInverted : Style.fgMuted
                        font { family: Style.iconFont; pixelSize: Style.s(10) }
                    }
                    Text {
                        visible: BarState.noIdleLock
                        anchors.verticalCenter: parent.verticalCenter
                        text: "NO-LOCK"
                        color: Style.fgInverted
                        font { family: Style.fontHeader; pixelSize: Style.s(9); letterSpacing: Style.trackingLabel }
                    }
                }

                MouseArea {
                    id: idleChipMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BarState.toggleNoIdleLock()
                }
            }

            // Telemetry Chip (CPU | MEM | TMP | BAT -> opens SYS Drawer)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: statsRow.implicitWidth + Style.s(14)
                height: Style.s(24)
                color: BarState.activeDrawer === "sys" ? Style.accentSweep
                     : (statsMa.containsMouse ? Style.surfaceHover : Style.surfaceItem)
                border.width: Style.borderWidth
                border.color: (BarState.activeDrawer === "sys" || statsMa.containsMouse) ? Style.fgPrimary : Style.borderSubtle

                Behavior on color { ColorAnimation { duration: Style.animSweep } }

                Row {
                    id: statsRow
                    anchors.centerIn: parent
                    spacing: Style.s(8)

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "CPU " + Math.round(TelemetryService.cpuFrac * 100) + "%"
                        color: BarState.activeDrawer === "sys" ? Style.fgInverted : Style.fgPrimary
                        font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "MEM " + Math.round(TelemetryService.memFrac * 100) + "%"
                        color: BarState.activeDrawer === "sys" ? Style.fgInverted : Style.fgMuted
                        font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(TelemetryService.cpuTemp) + "°"
                        color: BarState.activeDrawer === "sys" ? Style.fgInverted
                             : (TelemetryService.cpuTemp >= 80 ? Style.red : Style.fgMuted)
                        font { family: Style.fontHeader; pixelSize: Style.s(10) }
                    }
                    BatteryIcon {
                        visible: TelemetryService.hasBattery
                        anchors.verticalCenter: parent.verticalCenter
                        percent: TelemetryService.batPct
                        charging: TelemetryService.charging
                        color: BarState.activeDrawer === "sys" ? Style.fgInverted : TelemetryService.batColor
                        iconHeight: Style.s(10)
                    }
                }

                MouseArea {
                    id: statsMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        BarState.toggleDrawer("sys")
                        if (BarState.activeDrawer === "sys") TelemetryService.pollGpuNow()
                    }
                }
            }

            // Clipboard History Chip (opens CLIP Drawer)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.s(26)
                height: Style.s(24)
                color: BarState.activeDrawer === "clip" ? Style.accentSweep
                     : (clipMa.containsMouse ? Style.surfaceHover : Style.surfaceItem)
                border.width: Style.borderWidth
                border.color: (BarState.activeDrawer === "clip" || clipMa.containsMouse) ? Style.fgPrimary : Style.borderSubtle

                Behavior on color { ColorAnimation { duration: Style.animSweep } }

                Text {
                    anchors.centerIn: parent
                    text: "\uf0ea"
                    color: BarState.activeDrawer === "clip" ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.iconFont; pixelSize: Style.s(11) }
                }

                MouseArea {
                    id: clipMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BarState.toggleDrawer("clip")
                }
            }

            // Network / Bluetooth / Controls Chip (opens CTRL Drawer)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: ctrlRow.implicitWidth + Style.s(14)
                height: Style.s(24)
                color: BarState.activeDrawer === "ctrl" ? Style.accentSweep
                     : (ctrlMa.containsMouse ? Style.surfaceHover : Style.surfaceItem)
                border.width: Style.borderWidth
                border.color: (BarState.activeDrawer === "ctrl" || ctrlMa.containsMouse) ? Style.fgPrimary : Style.borderNormal

                Behavior on color { ColorAnimation { duration: Style.animSweep } }

                Row {
                    id: ctrlRow
                    anchors.centerIn: parent
                    spacing: Style.s(6)

                    Text {
                        visible: win.ethStatus === "connected" || !win.wifiConnected
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.ethStatus === "connected" ? "\uf796" : "\uf1eb"
                        color: BarState.activeDrawer === "ctrl" ? Style.fgInverted
                             : (win.ethStatus === "connected" ? Style.fgPrimary : Style.fgMuted)
                        font { family: Style.iconFont; pixelSize: Style.s(11) }
                    }
                    SignalBars {
                        visible: win.ethStatus !== "connected" && win.wifiConnected
                        anchors.verticalCenter: parent.verticalCenter
                        signalPercent: win.wifiSignal
                        activeColor: BarState.activeDrawer === "ctrl" ? Style.fgInverted : Style.fgPrimary
                        inactiveColor: Style.track
                        maxBarHeight: Style.s(10)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.ethStatus === "connected" ? "ETH" : (win.wifiSsid || "OFFLINE")
                        color: BarState.activeDrawer === "ctrl" ? Style.fgInverted
                             : (win.wifiConnected || win.ethStatus === "connected" ? Style.fgPrimary : Style.fgMuted)
                        font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, Style.s(90))
                    }
                    Text {
                        visible: win.connectedBt.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uf293"
                        color: BarState.activeDrawer === "ctrl" ? Style.fgInverted : Style.blue
                        font { family: Style.iconFont; pixelSize: Style.s(11) }
                    }
                }

                MouseArea {
                    id: ctrlMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BarState.toggleDrawer("ctrl")
                }
            }
        }
    }
}
