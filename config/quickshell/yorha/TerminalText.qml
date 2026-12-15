import QtQuick

// True character-by-character YoRHa terminal typewriter with a pixel-locked trailing cursor.
// Timer runs ONLY while typing and stops immediately when complete (zero idle CPU).
Item {
    id: root

    property string fullText: ""
    property bool shown: true
    property int delay: 0
    property int charInterval: 20
    property int exitDuration: 140
    property string fontFamily: Style.fontHeader
    property int fontSize: Style.s(11)
    property real letterSpacing: Style.trackingHeader
    property color textColor: Style.fgPrimary

    property int _visibleCount: 0
    property bool _cursorVisible: false

    readonly property int _cursorWidth: Math.max(5, Math.round(fontSize * 0.48))

    implicitWidth: ghostLabel.implicitWidth + _cursorWidth + 4
    implicitHeight: ghostLabel.implicitHeight

    function restartReveal() {
        _startReveal()
    }

    function _startReveal() {
        fadeOutAnim.stop()
        delayTimer.stop()
        typeTimer.stop()
        cursorHideTimer.stop()
        _visibleCount = 0
        _cursorVisible = false
        contentRow.opacity = 1.0

        if (fullText.length === 0) return
        if (delay > 0) {
            delayTimer.start()
        } else {
            _cursorVisible = true
            typeTimer.start()
        }
    }

    onShownChanged: {
        if (shown) {
            _startReveal()
        } else {
            delayTimer.stop()
            typeTimer.stop()
            cursorHideTimer.stop()
            _cursorVisible = false
            fadeOutAnim.restart()
        }
    }

    onFullTextChanged: {
        if (shown) _startReveal()
    }

    Component.onCompleted: {
        if (shown) _startReveal()
    }

    Timer {
        id: delayTimer
        interval: Math.max(1, root.delay)
        repeat: false
        onTriggered: {
            if (root.shown) {
                root._cursorVisible = true
                typeTimer.start()
            }
        }
    }

    Timer {
        id: typeTimer
        interval: root.charInterval
        repeat: true
        onTriggered: {
            if (root._visibleCount < root.fullText.length) {
                root._visibleCount += 1
            } else {
                typeTimer.stop()
                cursorHideTimer.start()
            }
        }
    }

    Timer {
        id: cursorHideTimer
        interval: 200
        repeat: false
        onTriggered: root._cursorVisible = false
    }

    NumberAnimation {
        id: fadeOutAnim
        target: contentRow
        property: "opacity"
        to: 0.0
        duration: root.exitDuration
        easing.type: Easing.InCubic
    }

    Text {
        id: ghostLabel
        visible: false
        text: root.fullText
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.weight: Font.Normal
        font.letterSpacing: root.letterSpacing
    }

    Row {
        id: contentRow
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        opacity: root.shown ? 1.0 : 0.0

        Text {
            id: label
            text: root.fullText.substring(0, root._visibleCount)
            font.family: root.fontFamily
            font.pixelSize: root.fontSize
            font.weight: Font.Normal
            font.letterSpacing: root.letterSpacing
            color: root.textColor
        }

        Rectangle {
            visible: root._cursorVisible
            width: root._cursorWidth
            height: Math.max(9, Math.round(root.fontSize * 0.92))
            anchors.verticalCenter: label.verticalCenter
            color: root.textColor
        }
    }
}
