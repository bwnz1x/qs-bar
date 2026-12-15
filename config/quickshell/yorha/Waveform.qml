import QtQuick

// Sharp YoRHa equalizer waveform bars (0px radius).
Row {
    id: wf
    property bool playing: true
    property color color: Style.fgPrimary
    property int bars: 5
    property real maxH: Style.s(14)
    property real barW: Math.max(2, Math.round(maxH * 0.2))

    spacing: Math.max(1, Math.round(maxH * 0.14))
    height: maxH

    Repeater {
        model: wf.bars
        delegate: Rectangle {
            id: bar
            required property int index
            property real minH: Math.max(2, Math.round(wf.maxH * 0.2))
            property real h: minH

            anchors.verticalCenter: parent.verticalCenter
            width: wf.barW
            radius: Style.radius
            height: wf.playing ? h : minH
            color: wf.color

            Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
            Behavior on color { ColorAnimation { duration: 300 } }

            Timer {
                interval: 150 + bar.index * 41
                running: wf.playing && wf.visible
                repeat: true
                onTriggered: bar.h = bar.minH + Math.random() * (wf.maxH - bar.minH)
            }
        }
    }
}
