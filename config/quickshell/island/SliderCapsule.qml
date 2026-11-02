import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property real value: 0             // 0..1
    property string icon: ""
    property real iconSize: Style.s(15)
    property color iconColor: ""        // if empty, auto-computed
    property color fillColor: "#ffffff"
    property color trackColor: "#262629"

    signal moved(real val)
    signal committed(real val)
    signal iconClicked()

    implicitWidth: Style.s(200)
    implicitHeight: Style.s(36)

    readonly property real frac: Math.max(0, Math.min(1, value))

    // Track capsule
    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: root.trackColor
        clip: true

        // Filled active portion
        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: root.frac <= 0.005 ? 0 : parent.width * root.frac
            radius: parent.radius
            color: root.fillColor

            Behavior on width {
                enabled: !dragArea.pressed
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
        }
    }

    // Circular thumb knob at the edge of the filled section
    Rectangle {
        id: knob
        width: parent.height - Style.s(4)
        height: width
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(Style.s(2), Math.min(parent.width - width - Style.s(2), parent.width * root.frac - width / 2))
        color: "#ffffff"
        border { width: 1; color: "#d1d1d6" }

        Behavior on x {
            enabled: !dragArea.pressed
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
    }

    // Inset icon on the left
    Text {
        id: glyph
        anchors { left: parent.left; leftMargin: Style.s(13); verticalCenter: parent.verticalCenter }
        text: root.icon
        font { family: Style.iconFont; pixelSize: root.iconSize }
        color: {
            if (root.iconColor !== "") return root.iconColor
            return root.frac > 0.14 ? "#1c1c1e" : Style.text
        }
    }

    // Mouse control for clicking and dragging
    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function updateFromMouse(mouseX) {
            const raw = mouseX / root.width
            const clamped = Math.max(0, Math.min(1, raw))
            root.moved(clamped)
            root.committed(clamped)
        }

        onPressed: m => {
            if (m.x < Style.s(32)) {
                root.iconClicked()
            } else {
                updateFromMouse(m.x)
            }
        }
        onPositionChanged: m => {
            if (pressed) updateFromMouse(m.x)
        }
        onWheel: w => {
            const step = w.angleDelta.y > 0 ? 0.05 : -0.05
            const n = Math.max(0, Math.min(1, root.value + step))
            root.moved(n)
            root.committed(n)
        }
    }
}
