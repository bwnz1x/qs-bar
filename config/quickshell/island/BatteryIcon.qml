import QtQuick

// Battery glyph whose inner fill really reflects the charge level.
Item {
    id: root
    property real percent: 100
    property bool charging: false
    property color color: "white"
    property real iconHeight: Style.s(12)

    readonly property real nubW: Math.max(1, Math.round(iconHeight * 0.16))
    readonly property real pad: Math.max(1, Math.round(iconHeight * 0.2))

    implicitWidth: iconHeight * 2 + nubW + Math.max(1, Math.round(iconHeight * 0.08))
    implicitHeight: iconHeight

    readonly property real frac: Math.max(0, Math.min(1, percent / 100))

    Rectangle {
        id: body
        width: parent.width - root.nubW - Math.max(1, Math.round(root.iconHeight * 0.08))
        height: parent.height
        radius: height * 0.3
        color: "transparent"
        border { width: Math.max(1, Math.round(root.iconHeight * 0.12)); color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.55) }

        Rectangle {
            x: root.pad; y: root.pad
            height: parent.height - root.pad * 2
            width: Math.max(frac > 0 ? height * 0.5 : 0, (parent.width - root.pad * 2) * root.frac)
            radius: height * 0.2
            color: root.color
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
        Text {
            visible: root.charging
            anchors.centerIn: parent
            text: "\uf0e7"
            font { family: Style.iconFont; pixelSize: root.iconHeight * 0.75 }
            color: "#000000"
            style: Text.Outline
            styleColor: "#ffffff"
        }
    }
    // terminal nub
    Rectangle {
        anchors { left: body.right; leftMargin: Math.max(1, Math.round(root.iconHeight * 0.05)); verticalCenter: parent.verticalCenter }
        width: root.nubW; height: root.height * 0.4
        radius: Math.max(1, width / 2)
        color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.55)
    }
}
