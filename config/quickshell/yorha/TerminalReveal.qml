import QtQuick

// Lightweight YoRHa staggered slide-in / fade-out wrapper matching NierLogin.
// Runs once per transition; zero timers or animations when settled.
Item {
    id: root

    property bool shown: false
    property int delay: 0
    property int slideDistance: Style.s(14)
    property int duration: 200
    property int exitDuration: 140

    default property alias content: inner.data

    implicitWidth: inner.childrenRect.width
    implicitHeight: inner.childrenRect.height

    onShownChanged: {
        if (shown) {
            exitAnim.stop()
            revealAnim.stop()
            inner.opacity = 0
            inner.x = -root.slideDistance
            revealAnim.start()
        } else {
            revealAnim.stop()
            exitAnim.restart()
        }
    }

    Component.onCompleted: {
        if (shown) revealAnim.start()
    }

    Item {
        id: inner
        width: parent.width
        height: parent.height
        opacity: 0
        x: -root.slideDistance
    }

    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: inner; property: "opacity"; to: 0.0; duration: root.exitDuration; easing.type: Easing.InCubic }
        NumberAnimation { target: inner; property: "x"; to: Style.s(8); duration: root.exitDuration; easing.type: Easing.InCubic }
    }

    SequentialAnimation {
        id: revealAnim
        PauseAnimation { duration: root.delay }
        ParallelAnimation {
            NumberAnimation { target: inner; property: "opacity"; from: 0.0; to: 1.0; duration: root.duration; easing.type: Easing.OutCubic }
            NumberAnimation { target: inner; property: "x"; from: -root.slideDistance; to: 0; duration: root.duration + 25; easing.type: Easing.OutCubic }
        }
    }
}
