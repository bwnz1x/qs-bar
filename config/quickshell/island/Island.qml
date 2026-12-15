import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

PanelWindow {
    id: win
    required property var modelData
    screen: modelData

    anchors { top: true; left: true; right: true }
    implicitHeight: Style.s(400)                       // room for the expanded island (player / dash / notifications)
    exclusiveZone: Style.compactH + Style.gap * 2
    color: "transparent"
    WlrLayershell.namespace: "dynamic-island"
    WlrLayershell.layer: WlrLayer.Top

    // only the island itself takes input; the rest of the strip is click-through
    mask: Region { item: island }

    // ───────────────────────── data ─────────────────────────

    SystemClock { id: clock; precision: SystemClock.Seconds }

    readonly property MprisPlayer player: {
        const ps = Mpris.players.values
        return ps.find(p => p.isPlaying) ?? ps[0] ?? null
    }
    readonly property bool playing: player?.isPlaying ?? false
    readonly property real trackLen: player?.length ?? 0
    readonly property bool hasLen: trackLen > 0 && trackLen < 43200

    readonly property PwNode sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [win.sink] }
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false

    // screen brightness: reads whichever backlight device (intel_backlight, nvidia_0, etc.) is active
    property real brightness: 0           // 0..1
    Process {
        id: blProc
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do [ -d \"$d\" ] || continue; c=$(cat \"$d/brightness\" 2>/dev/null || echo 0); m=$(cat \"$d/max_brightness\" 2>/dev/null || echo 1); if [ \"$c\" -gt 0 ]; then awk -v c=\"$c\" -v m=\"$m\" 'BEGIN { print c / m }'; exit; fi; done; for d in /sys/class/backlight/*; do [ -d \"$d\" ] || continue; c=$(cat \"$d/brightness\" 2>/dev/null || echo 0); m=$(cat \"$d/max_brightness\" 2>/dev/null || echo 1); awk -v c=\"$c\" -v m=\"$m\" 'BEGIN { print c / m }'; exit; done"]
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
        interval: 180; repeat: true; running: true; triggeredOnStart: true
        onTriggered: if (!blProc.running) blProc.running = true
    }

    readonly property int wsId: Compositor.focusedWorkspaceId
    readonly property var wsList: Compositor.workspaceList
    function wsOccupied(id) {
        return Compositor.isOccupied(id)
    }

    // accent colour pulled from the album art (falls back to white)
    ColorQuantizer {
        id: quant
        source: win.player?.trackArtUrl ?? ""
        depth: 3
        rescaleSize: 48
    }
    readonly property color accent: {
        let best = null, score = -1
        const cs = quant.colors
        for (let i = 0; i < cs.length; i++) {
            const c = cs[i]
            const s = c.hsvSaturation * c.hsvValue
            if (c.hsvValue > 0.3 && s > score) { score = s; best = c }
        }
        if (!best || best.hsvSaturation < 0.15) return "#ffffff"
        return Qt.hsva(best.hsvHue, Math.min(best.hsvSaturation, 0.75), Math.max(best.hsvValue, 0.9), 1)
    }

    function fmt(s) {
        s = Math.max(0, Math.floor(s))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }
    function volIcon() {
        if (muted || volume <= 0) return String.fromCodePoint(0xF0581)
        return volume < 0.5 ? "\uf027" : "\uf028"
    }

    // ───────────────────────── state ─────────────────────────

    property bool expanded: false
    // expanded menu view: "media", "dash", "notifications"
    property string expandedView: "media"
    property string osd: ""               // "", "volume", "brightness", "workspace"
    property bool ready: false            // ignore change signals during startup

    // When a notification arrives:
    // - on not hover: display "notif" banner mode
    // - if hovered while banner is active: jump directly to "notifications" expanded menu
    readonly property bool hasBanner: NotificationCenter.isBannerActive && NotificationCenter.currentBanner !== null

    readonly property string mode: {
        if (expanded) {
            return expandedView === "notifications" ? "notifications"
                 : (expandedView === "media" && player !== null) ? "player" : "dash"
        }
        if (hasBanner) return "notif"
        if (osd !== "") return osd
        if (player !== null && playing) return "media"
        return "idle"
    }

    readonly property var sizes: ({
        idle:          [Style.s(200), Style.compactH],
        media:         [Style.s(300), Style.compactH],
        notif:         [Style.s(360), Style.compactH],
        workspace:     [Style.s(250), Style.compactH],
        volume:        [Style.s(320), Style.s(40)],
        brightness:    [Style.s(320), Style.s(40)],
        player:        [Style.s(430), Style.s(184)],
        dash:          [Style.s(430), Style.s(320)],
        notifications: [Style.s(440), Style.s(320)]
    })

    function cycleExpandedView() {
        if (expandedView === "media") expandedView = "dash"
        else if (expandedView === "dash") expandedView = "notifications"
        else expandedView = (player !== null) ? "media" : "dash"
    }

    function showOsd(kind) {
        if (!ready || expanded) return
        osd = kind
        osdTimer.restart()
    }

    Timer { interval: 1500; running: true; onTriggered: win.ready = true }
    Timer { id: osdTimer; interval: 1600; onTriggered: win.osd = "" }
    Timer { id: expandTimer; interval: 180; onTriggered: win.expanded = true }
    Timer { id: collapseTimer; interval: 350; onTriggered: win.expanded = false }

    // keep the progress bar moving
    Timer {
        interval: 1000; repeat: true
        running: win.playing && win.mode === "player"
        onTriggered: win.player?.positionChanged()
    }

    Connections {
        target: win.sink?.audio ?? null
        function onVolumeChanged() { win.showOsd("volume") }
        function onMutedChanged() { win.showOsd("volume") }
    }
    Connections {
        target: Compositor
        function onWorkspaceChanged() {
            win.showOsd("workspace")
        }
    }

    // ───────────────────────── the island ─────────────────────────

    Rectangle {
        id: island
        anchors.horizontalCenter: parent.horizontalCenter
        y: Style.gap
        width: win.sizes[win.mode][0]
        height: win.sizes[win.mode][1]
        radius: Math.min(height / 2, Style.s(40))
        color: Style.bg
        clip: true

        // smooth expansion that decelerates to a stop without bouncing
        Behavior on width  { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        HoverHandler {
            onHoveredChanged: {
                if (hovered) {
                    collapseTimer.stop()
                    // If a notification is actively showing its banner when hovered, open the notification center directly!
                    if (win.hasBanner) {
                        win.expandedView = "notifications"
                    }
                    expandTimer.restart()
                } else {
                    expandTimer.stop()
                    collapseTimer.restart()
                }
            }
        }

        // background click / scroll handling (sits under the content)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: m => {
                if (m.button === Qt.MiddleButton) win.player?.togglePlaying()
                else if (m.button === Qt.RightButton && win.sink) win.sink.audio.muted = !win.muted
                else if (win.expanded) win.cycleExpandedView()   // swap media -> dash -> notifications
            }
            onWheel: w => {
                if (!win.sink?.audio) return
                const step = w.angleDelta.y > 0 ? 0.05 : -0.05
                win.sink.audio.volume = Math.max(0, Math.min(1.5, win.volume + step))
            }
        }

        // ── idle: clock • live indicators • workspace ──
        View {
            active: win.mode === "idle"
            width: win.sizes.idle[0] - Style.s(32)
            height: Style.compactH

            Text {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: Qt.formatDateTime(clock.date, "h:mm")
                color: Style.text
                font { family: Style.font; pixelSize: Style.s(14); weight: Font.DemiBold }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Style.s(8)

                // Pulsing red dot when screen recording
                Rectangle {
                    visible: AudioService.screenRecording
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.s(7); height: Style.s(7); radius: width / 2
                    color: Style.red
                    SequentialAnimation on opacity {
                        running: AudioService.screenRecording
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.25; duration: 700 }
                        NumberAnimation { from: 0.25; to: 1.0; duration: 700 }
                    }
                }

                // Live orange mic-in-use dot (macOS/iOS Dynamic Island style)
                Rectangle {
                    visible: AudioService.micInUse
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.s(7); height: Style.s(7); radius: width / 2
                    color: Style.orange
                }

                // Subtle DND bell-slash indicator
                Text {
                    visible: NotificationCenter.dndEnabled
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\uf1f6"
                    color: Style.orange
                    font { family: Style.iconFont; pixelSize: Style.s(11) }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.wsId
                    color: Style.dim
                    font { family: Style.font; pixelSize: Style.s(13); weight: Font.DemiBold }
                }
            }
        }

        // ── notification banner (on not hover) ──
        View {
            active: win.mode === "notif"
            width: win.sizes.notif[0] - Style.s(24)
            height: Style.compactH

            RowLayout {
                anchors.fill: parent
                spacing: Style.s(10)

                // App Icon or default bell
                Item {
                    Layout.preferredWidth: Style.s(24)
                    Layout.preferredHeight: Style.s(24)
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
                        font { family: Style.iconFont; pixelSize: Style.s(14) }
                    }
                }

                // Stage 0: Brief "New Notification"
                Item {
                    visible: NotificationCenter.bannerStage === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    RowLayout {
                        anchors.fill: parent
                        spacing: Style.s(6)
                        Text {
                            text: "New Notification"
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(13); weight: Font.DemiBold }
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        Text {
                            text: NotificationCenter.currentBanner?.appName || ""
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(11) }
                        }
                    }
                }

                // Stage 1: Scrolled Title / Content
                Item {
                    visible: NotificationCenter.bannerStage === 1
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Row {
                        id: marqueeRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Style.s(8)

                        Text {
                            text: NotificationCenter.currentBanner?.summary || ""
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(13); weight: Font.DemiBold }
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            visible: (NotificationCenter.currentBanner?.body || "") !== ""
                            text: "·"
                            color: Style.dim
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            visible: (NotificationCenter.currentBanner?.body || "") !== ""
                            text: NotificationCenter.currentBanner?.body || ""
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(12) }
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        // Smooth marquee scroll if the text exceeds the container width
                        NumberAnimation on x {
                            running: win.mode === "notif" && NotificationCenter.bannerStage === 1 && marqueeRow.width > (win.sizes.notif[0] - Style.s(80))
                            from: 0
                            to: -(marqueeRow.width - (win.sizes.notif[0] - Style.s(80)) + Style.s(10))
                            duration: Math.max(2500, marqueeRow.width * 18)
                            loops: 1
                            easing.type: Easing.Linear
                        }
                    }
                }
            }
        }

        // ── compact media: art • waveform ──
        View {
            active: win.mode === "media"
            width: win.sizes.media[0] - Style.s(20)
            height: Style.compactH

            ClippingRectangle {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: Style.s(24); height: Style.s(24); radius: Style.s(7)
                color: Style.track
                Image {
                    anchors.fill: parent
                    source: win.player?.trackArtUrl ?? ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize { width: Style.s(64); height: Style.s(64) }
                }
            }
            Row {
                anchors.centerIn: parent
                spacing: Style.s(6)
                Rectangle {
                    visible: AudioService.screenRecording
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.s(6); height: Style.s(6); radius: width / 2
                    color: Style.red
                }
                Rectangle {
                    visible: AudioService.micInUse
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.s(6); height: Style.s(6); radius: width / 2
                    color: Style.orange
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(clock.date, "h:mm")
                    color: Style.text
                    font { family: Style.font; pixelSize: Style.s(14); weight: Font.DemiBold }
                }
                Text {
                    visible: NotificationCenter.dndEnabled
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\uf1f6"
                    color: Style.orange
                    font { family: Style.iconFont; pixelSize: Style.s(10) }
                }
            }
            Waveform {
                anchors { right: parent.right; rightMargin: Style.s(4); verticalCenter: parent.verticalCenter }
                playing: win.playing
                color: win.accent
                maxH: Style.s(16)
            }
        }

        // ── workspace OSD ──
        View {
            active: win.mode === "workspace"
            width: win.sizes.workspace[0] - Style.s(36)
            height: Style.compactH

            Text {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: "Workspace " + win.wsId
                color: Style.text
                font { family: Style.font; pixelSize: Style.s(13); weight: Font.DemiBold }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Style.s(4)
                Repeater {
                    model: win.wsList.slice(0, 6)
                    delegate: Rectangle {
                        required property int modelData
                        readonly property bool on: modelData === win.wsId
                        anchors.verticalCenter: parent.verticalCenter
                        width: on ? Style.s(14) : Style.s(6); height: Style.s(6); radius: Style.s(3)
                        color: on ? Style.text : win.wsOccupied(modelData) ? Style.dim : Style.track
                        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                    }
                }
            }
        }

        // ── volume OSD ──
        View {
            active: win.mode === "volume"
            width: win.sizes.volume[0] - Style.s(36)
            height: Style.s(40)

            RowLayout {
                anchors.fill: parent
                spacing: Style.s(12)
                Text {
                    Layout.preferredWidth: Style.s(20)
                    text: win.volIcon()
                    color: win.muted ? Style.dim : Style.text
                    font { family: Style.iconFont; pixelSize: Style.s(16) }
                }
                Rectangle {
                    Layout.fillWidth: true
                    height: Style.s(6); radius: Style.s(3)
                    color: Style.track
                    Rectangle {
                        height: parent.height; radius: Style.s(3)
                        width: parent.width * Math.min(1, win.muted ? 0 : win.volume)
                        color: Style.text
                        Behavior on width { NumberAnimation { duration: 120 } }
                    }
                }
                Text {
                    Layout.preferredWidth: Style.s(34)
                    horizontalAlignment: Text.AlignRight
                    text: win.muted ? "Off" : Math.round(win.volume * 100)
                    color: Style.dim
                    font { family: Style.font; pixelSize: Style.s(13); weight: Font.DemiBold }
                }
            }
        }

        // ── brightness OSD ──
        View {
            active: win.mode === "brightness"
            width: win.sizes.brightness[0] - Style.s(36)
            height: Style.s(40)

            RowLayout {
                anchors.fill: parent
                spacing: Style.s(12)
                Text {
                    Layout.preferredWidth: Style.s(20)
                    horizontalAlignment: Text.AlignHCenter
                    text: "\uf185"
                    color: Style.text
                    font { family: Style.iconFont; pixelSize: Style.s(16) }
                }
                Rectangle {
                    Layout.fillWidth: true
                    height: Style.s(6); radius: Style.s(3)
                    color: Style.track
                    Rectangle {
                        height: parent.height; radius: Style.s(3)
                        width: parent.width * win.brightness
                        color: Style.text
                        Behavior on width { NumberAnimation { duration: 120 } }
                    }
                }
                Text {
                    Layout.preferredWidth: Style.s(34)
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(win.brightness * 100)
                    color: Style.dim
                    font { family: Style.font; pixelSize: Style.s(13); weight: Font.DemiBold }
                }
            }
        }

        // ── expanded: now playing ──
        View {
            active: win.mode === "player"
            width: win.sizes.player[0] - Style.s(44)
            height: win.sizes.player[1] - Style.s(36)

            ColumnLayout {
                anchors.fill: parent
                spacing: Style.s(12)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.s(14)

                    ClippingRectangle {
                        Layout.preferredWidth: Style.s(60); Layout.preferredHeight: Style.s(60)
                        radius: Style.s(14)
                        color: Style.track
                        Image {
                            anchors.fill: parent
                            source: win.player?.trackArtUrl ?? ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize { width: Style.s(160); height: Style.s(160) }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !(win.player?.trackArtUrl)
                            text: "\uf001"
                            color: Style.dim
                            font { family: Style.iconFont; pixelSize: Style.s(22) }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Style.s(2)
                        Text {
                            Layout.fillWidth: true
                            text: win.player?.trackTitle || "Not Playing"
                            elide: Text.ElideRight
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(15); weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: win.player?.trackArtist || win.player?.identity || ""
                            elide: Text.ElideRight
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(13) }
                        }
                    }
                    Waveform {
                        Layout.alignment: Qt.AlignVCenter
                        playing: win.playing
                        color: win.accent
                        maxH: Style.s(20)
                    }
                }

                // progress
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.s(10)
                    visible: win.hasLen
                    Text {
                        Layout.preferredWidth: Style.s(34)
                        text: win.fmt(win.player?.position ?? 0)
                        color: Style.dim
                        font { family: Style.font; pixelSize: Style.s(11); weight: Font.Medium }
                    }
                    Item {
                        Layout.fillWidth: true
                        height: Style.s(12)
                        Rectangle {
                            id: trackBar
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: seek.containsMouse ? Style.s(8) : Style.s(5)
                            radius: height / 2
                            color: Style.track
                            Behavior on height { NumberAnimation { duration: 150 } }
                            Rectangle {
                                height: parent.height; radius: parent.radius
                                width: parent.width * Math.min(1, (win.player?.position ?? 0) / Math.max(1, win.trackLen))
                                color: Style.text
                            }
                        }
                        MouseArea {
                            id: seek
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: win.player?.canSeek ?? false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => win.player.position = (m.x / width) * win.trackLen
                        }
                    }
                    Text {
                        Layout.preferredWidth: Style.s(38)
                        horizontalAlignment: Text.AlignRight
                        text: "-" + win.fmt(win.trackLen - (win.player?.position ?? 0))
                        color: Style.dim
                        font { family: Style.font; pixelSize: Style.s(11); weight: Font.Medium }
                    }
                }

                // controls
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Style.s(44)
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uf048"; size: Style.s(20)
                        onClicked: win.player?.previous()
                    }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.playing ? "\uf04c" : "\uf04b"; size: Style.s(26)
                        onClicked: win.player?.togglePlaying()
                    }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uf051"; size: Style.s(20)
                        onClicked: win.player?.next()
                    }
                }
            }
        }

        // ── expanded: dashboard (clock, weather, mini calendar, workspaces) ──
        View {
            active: win.mode === "dash"
            width: win.sizes.dash[0] - Style.s(44)
            height: win.sizes.dash[1] - Style.s(32)

            ColumnLayout {
                anchors.fill: parent
                spacing: Style.s(10)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.s(10)

                    ColumnLayout {
                        spacing: 0
                        Text {
                            text: Qt.formatDateTime(clock.date, "h:mm")
                            color: Style.text
                            font { family: Style.font; pixelSize: Style.s(36); weight: Font.Light }
                        }
                        Text {
                            text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(12); weight: Font.Medium }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    ColumnLayout {
                        spacing: Style.s(4)
                        Layout.alignment: Qt.AlignVCenter

                        // Live weather pill (click to refresh)
                        Rectangle {
                            Layout.alignment: Qt.AlignRight
                            implicitWidth: weatherRow.implicitWidth + Style.s(16)
                            implicitHeight: Style.s(26)
                            radius: Style.s(13)
                            color: weatherMa.containsMouse ? "#2c2c2e" : "#1c1c1e"

                            Row {
                                id: weatherRow
                                anchors.centerIn: parent
                                spacing: Style.s(6)
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: WeatherService.icon
                                    color: WeatherService.available ? Style.orange : Style.dim
                                    font { family: Style.iconFont; pixelSize: Style.s(12) }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: WeatherService.available
                                          ? (WeatherService.tempC + "°C  ·  " + WeatherService.condition)
                                          : (WeatherService.loading ? "Updating..." : "Weather")
                                    color: Style.text
                                    font { family: Style.font; pixelSize: Style.s(11); weight: Font.Medium }
                                    elide: Text.ElideRight
                                    width: Math.min(implicitWidth, Style.s(150))
                                }
                            }

                            MouseArea {
                                id: weatherMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WeatherService.refresh()
                            }
                        }

                        // Volume readout & quick mute
                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            spacing: Style.s(8)
                            Text {
                                text: win.muted ? "Muted" : Math.round(win.volume * 100) + "%"
                                color: Style.dim
                                font { family: Style.font; pixelSize: Style.s(12); weight: Font.DemiBold }
                            }
                            IconButton {
                                Layout.preferredWidth: Style.s(20)
                                text: win.volIcon(); size: Style.s(15)
                                color: win.muted ? Style.dim : Style.text
                                onClicked: if (win.sink) win.sink.audio.muted = !win.muted
                            }
                        }
                    }
                }

                // Compact monthly calendar
                MiniCalendar {
                    Layout.fillWidth: true
                    today: clock.date
                }

                // workspaces
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Style.s(6)
                    Repeater {
                        model: win.wsList
                        delegate: Rectangle {
                            id: dot
                            required property int modelData
                            readonly property bool on: modelData === win.wsId
                            width: on ? Style.s(34) : Style.s(22); height: Style.s(22); radius: height / 2
                            color: on ? Style.text : dotArea.containsMouse ? "#48484a"
                                 : win.wsOccupied(modelData) ? Style.track : "#1c1c1e"
                            Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Text {
                                anchors.centerIn: parent
                                text: dot.modelData
                                color: dot.on ? Style.bg : Style.dim
                                font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                            }
                            MouseArea {
                                id: dotArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Compositor.focusWorkspace(dot.modelData)
                            }
                        }
                    }
                }
            }
        }

        // ── expanded: notification center ──
        View {
            active: win.mode === "notifications"
            width: win.sizes.notifications[0] - Style.s(36)
            height: win.sizes.notifications[1] - Style.s(32)

            ColumnLayout {
                anchors.fill: parent
                spacing: Style.s(10)

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Notification Center"
                        color: Style.text
                        font { family: Style.font; pixelSize: Style.s(15); weight: Font.DemiBold }
                        Layout.fillWidth: true
                    }

                    Text {
                        visible: NotificationCenter.history.length > 0
                        text: "Clear All"
                        color: Style.dim
                        font { family: Style.font; pixelSize: Style.s(11); weight: Font.Medium }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NotificationCenter.clearAll()
                        }
                    }
                }

                // Empty State
                Item {
                    visible: NotificationCenter.history.length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Column {
                        anchors.centerIn: parent
                        spacing: Style.s(8)
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "\uf0f3"
                            color: Style.dim
                            font { family: Style.iconFont; pixelSize: Style.s(28) }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "No New Notifications"
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(13) }
                        }
                    }
                }

                // Grouped Notification List
                ListView {
                    visible: NotificationCenter.history.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: Style.s(12)
                    model: NotificationCenter.getGroupedNotifications()

                    delegate: Column {
                        id: sectionCol
                        required property var modelData
                        width: ListView.view.width
                        spacing: Style.s(6)

                        // Section Title: Now / Today / Yesterday / Older
                        Text {
                            text: sectionCol.modelData.sectionTitle
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(11); weight: Font.Bold }
                        }

                        // App Groups in this Section
                        Repeater {
                            model: sectionCol.modelData.appGroups
                            delegate: Column {
                                id: appGroupCol
                                required property var modelData
                                width: sectionCol.width
                                spacing: Style.s(4)

                                // App Header
                                Row {
                                    spacing: Style.s(6)
                                    Image {
                                        width: Style.s(14); height: Style.s(14)
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: appGroupCol.modelData.appIcon || ""
                                        fillMode: Image.PreserveAspectFit
                                        visible: status === Image.Ready
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: appGroupCol.modelData.appName
                                        color: Style.dim
                                        font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                                    }
                                }

                                // List of notifications for this app
                                Repeater {
                                    model: appGroupCol.modelData.list
                                    delegate: Rectangle {
                                        id: notifCard
                                        required property var modelData
                                        width: appGroupCol.width
                                        height: notifCardCol.implicitHeight + Style.s(16)
                                        radius: Style.s(12)
                                        color: notifMa.containsMouse ? "#242426" : "#1c1c1e"

                                        ColumnLayout {
                                            id: notifCardCol
                                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Style.s(8) }
                                            spacing: Style.s(2)

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: Style.s(6)
                                                Text {
                                                    text: notifCard.modelData.summary || "Notification"
                                                    color: Style.text
                                                    font { family: Style.font; pixelSize: Style.s(12); weight: Font.DemiBold }
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    text: Qt.formatDateTime(notifCard.modelData.time, "h:mm ap")
                                                    color: Style.dim
                                                    font { family: Style.font; pixelSize: Style.s(10) }
                                                }
                                                Rectangle {
                                                    Layout.preferredWidth: Style.s(18)
                                                    Layout.preferredHeight: Style.s(18)
                                                    radius: Style.s(9)
                                                    color: dismissMa.containsMouse ? "#3a3a3c" : "transparent"
                                                    opacity: (notifMa.containsMouse || dismissMa.containsMouse) ? 1.0 : 0.45
                                                    Behavior on opacity { NumberAnimation { duration: 120 } }

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "\uf00d"
                                                        color: dismissMa.containsMouse ? Style.text : Style.dim
                                                        font { family: Style.iconFont; pixelSize: Style.s(9) }
                                                    }
                                                    MouseArea {
                                                        id: dismissMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: NotificationCenter.dismissNotification(notifCard.modelData)
                                                    }
                                                }
                                            }

                                            Text {
                                                visible: (notifCard.modelData.body || "") !== ""
                                                text: notifCard.modelData.body
                                                color: Style.dim
                                                font { family: Style.font; pixelSize: Style.s(11) }
                                                Layout.fillWidth: true
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: notifMa
                                            anchors.fill: parent
                                            z: -1
                                            hoverEnabled: true
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: mouse => {
                                                if (mouse.button === Qt.RightButton) {
                                                    NotificationCenter.dismissNotification(notifCard.modelData)
                                                } else {
                                                    NotificationCenter.triggerAction(notifCard.modelData)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
