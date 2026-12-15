import QtQuick

// Sharp YoRHa stepped signal bars (0px radius).
Row {
    id: root
    property real signalPercent: 0    // 0 to 100
    property int barCount: 4
    property color activeColor: Style.fgPrimary
    property color inactiveColor: Style.track
    property real maxBarHeight: Style.s(11)
    property real barWidth: Math.max(2, Math.round(maxBarHeight * 0.25))
    property real barSpacing: Math.max(1, Math.round(maxBarHeight * 0.14))

    spacing: barSpacing
    height: maxBarHeight

    Repeater {
        model: root.barCount
        delegate: Rectangle {
            required property int index
            readonly property real threshold: ((index + 1) / root.barCount) * 100 - (100 / (root.barCount * 2))
            readonly property bool filled: root.signalPercent > threshold || (index === 0 && root.signalPercent > 5)
            readonly property real h: Math.max(Math.round(root.maxBarHeight * 0.25), (root.maxBarHeight / root.barCount) * (index + 1))

            anchors.bottom: parent.bottom
            width: root.barWidth
            height: h
            radius: Style.radius
            color: filled ? root.activeColor : root.inactiveColor

            Behavior on color { ColorAnimation { duration: 180 } }
        }
    }
}
