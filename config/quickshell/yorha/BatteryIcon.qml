import QtQuick

// Sharp YoRHa rectangular battery telemetry cell (0px radius).
Item {
    id: root
    property real percent: 100
    property bool charging: false
    property color color: Style.fgPrimary
    property real iconHeight: Style.s(11)

    readonly property real nubW: Math.max(2, Math.round(iconHeight * 0.18))
    readonly property real pad: Math.max(1, Math.round(iconHeight * 0.18))

    implicitWidth: iconHeight * 2.1 + nubW + Math.max(1, Math.round(iconHeight * 0.1))
    implicitHeight: iconHeight

    readonly property real frac: Math.max(0, Math.min(1, percent / 100))

    Rectangle {
        id: body
        width: parent.width - root.nubW - Math.max(1, Math.round(root.iconHeight * 0.1))
        height: parent.height
        radius: Style.radius
        color: "transparent"
        border {
            width: Style.borderWidth
            color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.72)
        }

        Rectangle {
            x: root.pad
            y: root.pad
            height: Math.max(1, parent.height - root.pad * 2)
            width: Math.max(frac > 0 ? Style.s(2) : 0, (parent.width - root.pad * 2) * root.frac)
            radius: Style.radius
            color: root.color
            Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
        }

        Text {
            visible: root.charging
            anchors.centerIn: parent
            text: "\uf0e7"
            font { family: Style.iconFont; pixelSize: root.iconHeight * 0.78 }
            color: Style.fgInverted
            style: Text.Outline
            styleColor: Style.fgPrimary
        }
    }

    // Sharp terminal nub
    Rectangle {
        anchors {
            left: body.right
            leftMargin: Math.max(1, Math.round(root.iconHeight * 0.08))
            verticalCenter: parent.verticalCenter
        }
        width: root.nubW
        height: Math.max(4, Math.round(root.height * 0.48))
        radius: Style.radius
        color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.72)
    }
}
