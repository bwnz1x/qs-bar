import QtQuick

Item {
    id: btn
    signal clicked()
    property string text: ""
    property real size: Style.s(18)
    property color color: Style.fgPrimary
    property bool framed: false

    implicitWidth: framed ? Math.max(Style.s(30), glyph.implicitWidth + Style.s(14)) : glyph.implicitWidth
    implicitHeight: framed ? Math.max(Style.s(28), glyph.implicitHeight + Style.s(10)) : glyph.implicitHeight

    Rectangle {
        visible: btn.framed
        anchors.fill: parent
        color: Style.surfaceItem
        border.width: Style.borderWidth
        border.color: area.containsMouse ? Style.fgPrimary : Style.borderNormal
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: area.containsMouse ? parent.width : 0
            color: Style.accentSweep
            Behavior on width { NumberAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }
        }
    }

    Text {
        id: glyph
        anchors.centerIn: parent
        text: btn.text
        color: (btn.framed && area.containsMouse) ? Style.fgInverted : btn.color
        font.family: Style.iconFont
        font.pixelSize: btn.size
        opacity: (!btn.framed && area.containsMouse) ? 0.65 : 1.0
        scale: area.pressed ? 0.9 : 1.0
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter

        Behavior on color { ColorAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 100 } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: btn.framed ? 0 : -Style.s(6)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
