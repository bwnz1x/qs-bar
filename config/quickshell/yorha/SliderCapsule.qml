import QtQuick
import QtQuick.Layouts

// Tactical YoRHa OS bar slider: sharp 0px corners, inverted icon cell, crisp border, fill bar + readout.
Item {
    id: root
    property real value: 0             // 0..1
    property string icon: ""
    property real iconSize: Style.s(13)
    property var iconColor: null
    property color fillColor: Style.fgPrimary
    property color trackColor: Style.surfaceItem

    signal moved(real val)
    signal committed(real val)
    signal iconClicked()

    implicitWidth: Style.s(200)
    implicitHeight: Style.s(32)

    readonly property real frac: Math.max(0, Math.min(1, value))
    readonly property real iconCellW: height

    Rectangle {
        id: frame
        anchors.fill: parent
        radius: Style.radius
        color: root.trackColor
        border.width: Style.borderWidth
        border.color: dragArea.containsMouse ? Style.fgPrimary : Style.borderNormal
        clip: true

        Behavior on border.color { ColorAnimation { duration: Style.animSweep } }

        // Left icon cell (inverted beige block, clickable e.g. mute)
        Rectangle {
            id: iconCell
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: root.iconCellW
            color: root.fillColor
            z: 3

            Text {
                anchors.centerIn: parent
                text: root.icon
                font { family: Style.iconFont; pixelSize: root.iconSize }
                color: root.iconColor ? root.iconColor : Style.fgInverted
            }
        }

        // Fill bar to the right of icon cell
        Item {
            id: barTrack
            anchors {
                left: iconCell.right
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                margins: Style.s(3)
            }
            z: 1

            Rectangle {
                id: fillRect
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: Math.max(0, parent.width * root.frac)
                color: Qt.rgba(root.fillColor.r, root.fillColor.g, root.fillColor.b, 0.85)

                Behavior on width {
                    enabled: !dragArea.pressed
                    NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                }
            }

            // Crisp right-edge marker tick
            Rectangle {
                visible: root.frac > 0.01 && root.frac < 0.99
                x: Math.max(0, fillRect.width - Style.s(2))
                anchors { top: parent.top; bottom: parent.bottom }
                width: Style.s(2)
                color: Style.fgPrimary
            }

            // Numeric readout overlaid on right
            Text {
                anchors { right: parent.right; rightMargin: Style.s(6); verticalCenter: parent.verticalCenter }
                text: Math.round(root.frac * 100) + "%"
                color: root.frac > 0.78 ? Style.fgInverted : Style.fgPrimary
                font {
                    family: Style.fontHeader
                    pixelSize: Style.s(10)
                    letterSpacing: Style.trackingLabel
                }
                z: 4
            }
        }
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function updateFromMouse(mouseX) {
            const startX = root.iconCellW + Style.s(3)
            const usableW = Math.max(1, root.width - startX - Style.s(3))
            const raw = (mouseX - startX) / usableW
            const clamped = Math.max(0, Math.min(1, raw))
            root.moved(clamped)
            root.committed(clamped)
        }

        onPressed: m => {
            if (m.x < root.iconCellW) {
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
