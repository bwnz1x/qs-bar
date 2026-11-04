import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property real value: 0             // 0..1
    property string icon: ""
    property real iconSize: Style.s(15)
    property var iconColor: null        // if null, auto-computed
    property color fillColor: "#ffffff"
    property color trackColor: "#262629"

    signal moved(real val)
    signal committed(real val)
    signal iconClicked()

    implicitWidth: Style.s(200)
    implicitHeight: Style.s(36)

    readonly property real frac: Math.max(0, Math.min(1, value))

    readonly property real pad: Style.s(2)
    readonly property real capsuleHeight: height - pad * 2
    readonly property real minWidth: capsuleHeight
    readonly property real maxWidth: width - pad * 2
    readonly property real targetWidth: minWidth + frac * (maxWidth - minWidth)

    // Outer track capsule
    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: root.trackColor
        clip: true

        // Single continuous white capsule (never indents, never forms a peanut)
        Rectangle {
            id: capsule
            x: root.pad
            anchors.verticalCenter: parent.verticalCenter
            height: root.capsuleHeight
            radius: height / 2
            width: root.targetWidth
            color: root.fillColor
            z: 1

            Behavior on width {
                enabled: !dragArea.pressed
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
        }

        // Circular knob at the right end of the capsule
        Rectangle {
            id: knob
            x: capsule.x + capsule.width - root.capsuleHeight
            anchors.verticalCenter: parent.verticalCenter
            width: root.capsuleHeight
            height: width
            radius: width / 2
            color: root.fillColor
            border { width: Math.max(1, Style.s(1)); color: "#d1d1d6" }
            z: 2
        }

        // Inset icon on the left (centered within the left circle cap)
        Text {
            id: glyph
            x: root.pad + (root.capsuleHeight - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font { family: Style.iconFont; pixelSize: root.iconSize }
            color: {
                if (root.iconColor) return root.iconColor
                return "#1c1c1e"
            }
            z: 3
        }
    }

    // Mouse control for clicking and dragging
    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function updateFromMouse(mouseX) {
            const minCenter = root.pad + root.capsuleHeight / 2
            const maxCenter = root.width - root.pad - root.capsuleHeight / 2
            const raw = (mouseX - minCenter) / (maxCenter - minCenter)
            const clamped = Math.max(0, Math.min(1, raw))
            root.moved(clamped)
            root.committed(clamped)
        }

        onPressed: m => {
            if (m.x < root.pad + root.capsuleHeight) {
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
