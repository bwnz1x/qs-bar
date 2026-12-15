import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

// [ AUDIO // PLAYBACK ] dropdown drawer content.
ColumnLayout {
    id: root
    spacing: Style.s(10)

    readonly property MprisPlayer player: {
        const ps = Mpris.players.values
        return ps.find(p => p.isPlaying) ?? ps[0] ?? null
    }
    readonly property bool playing: player?.isPlaying ?? false
    readonly property real trackLen: player?.length ?? 0
    readonly property bool hasLen: trackLen > 0 && trackLen < 43200

    function fmt(s) {
        s = Math.max(0, Math.floor(s))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    Timer {
        interval: 1000; repeat: true
        running: root.playing && BarState.activeDrawer === "media"
        onTriggered: root.player?.positionChanged()
    }

    YorhaHeader {
        Layout.fillWidth: true
        title: "[ AUDIO // PLAYBACK ]"
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.s(12)

        Rectangle {
            Layout.preferredWidth: Style.s(60); Layout.preferredHeight: Style.s(60)
            color: Style.surfaceItem
            border.width: Style.borderWidth
            border.color: Style.borderNormal
            clip: true

            Image {
                anchors.fill: parent
                anchors.margins: Style.borderWidth
                source: root.player?.trackArtUrl ?? ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize { width: Style.s(160); height: Style.s(160) }
            }
            Text {
                anchors.centerIn: parent
                visible: !(root.player?.trackArtUrl)
                text: "\uf001"
                color: Style.fgMuted
                font { family: Style.iconFont; pixelSize: Style.s(20) }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.s(3)
            Text {
                Layout.fillWidth: true
                text: root.player?.trackTitle || "NO SIGNAL"
                elide: Text.ElideRight
                color: Style.fgPrimary
                font { family: Style.fontHeader; pixelSize: Style.s(13); letterSpacing: Style.trackingBody }
            }
            Text {
                Layout.fillWidth: true
                text: (root.player?.trackArtist || root.player?.identity || "").toUpperCase()
                elide: Text.ElideRight
                color: Style.fgMuted
                font { family: Style.font; pixelSize: Style.s(10); letterSpacing: Style.trackingLabel }
            }
        }

        Waveform {
            Layout.alignment: Qt.AlignVCenter
            playing: root.playing
            color: Style.fgPrimary
            maxH: Style.s(18)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.s(10)
        visible: root.hasLen

        Text {
            Layout.preferredWidth: Style.s(34)
            text: root.fmt(root.player?.position ?? 0)
            color: Style.fgMuted
            font { family: Style.fontHeader; pixelSize: Style.s(10) }
        }

        Item {
            Layout.fillWidth: true
            height: Style.s(12)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: seek.containsMouse ? Style.s(8) : Style.s(6)
                color: Style.surfaceItem
                border.width: Style.borderWidth
                border.color: Style.borderSubtle
                Behavior on height { NumberAnimation { duration: 140 } }

                Rectangle {
                    x: Style.s(1); y: Style.s(1)
                    height: Math.max(1, parent.height - Style.s(2))
                    width: (parent.width - Style.s(2)) * Math.min(1, (root.player?.position ?? 0) / Math.max(1, root.trackLen))
                    color: Style.fgPrimary
                }
            }
            MouseArea {
                id: seek
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.player?.canSeek ?? false
                cursorShape: Qt.PointingHandCursor
                onClicked: m => root.player.position = (m.x / width) * root.trackLen
            }
        }

        Text {
            Layout.preferredWidth: Style.s(38)
            horizontalAlignment: Text.AlignRight
            text: "-" + root.fmt(root.trackLen - (root.player?.position ?? 0))
            color: Style.fgMuted
            font { family: Style.fontHeader; pixelSize: Style.s(10) }
        }
    }

    Row {
        Layout.alignment: Qt.AlignHCenter
        spacing: Style.s(18)
        IconButton {
            framed: true
            implicitWidth: Style.s(44); implicitHeight: Style.s(28)
            text: "\uf048"; size: Style.s(13)
            onClicked: root.player?.previous()
        }
        IconButton {
            framed: true
            implicitWidth: Style.s(56); implicitHeight: Style.s(28)
            text: root.playing ? "\uf04c" : "\uf04b"; size: Style.s(15)
            onClicked: root.player?.togglePlaying()
        }
        IconButton {
            framed: true
            implicitWidth: Style.s(44); implicitHeight: Style.s(28)
            text: "\uf051"; size: Style.s(13)
            onClicked: root.player?.next()
        }
    }
}
