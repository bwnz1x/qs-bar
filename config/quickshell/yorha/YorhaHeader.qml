import QtQuick
import QtQuick.Layouts

// Signature YoRHa OS section header bar: ■ [ TITLE ] with terminal typewriter cursor + hairline rule.
ColumnLayout {
    id: root
    property string title: ""
    property string actionText: ""
    property bool showAction: false
    property bool active: true
    signal actionClicked()

    spacing: Style.s(6)

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.s(8)

        Rectangle {
            Layout.preferredWidth: Style.s(7)
            Layout.preferredHeight: Style.s(7)
            color: Style.fgPrimary
        }

        TerminalText {
            Layout.fillWidth: true
            fullText: root.title
            shown: root.active && root.visible
            charInterval: 18
            fontSize: Style.s(11)
            letterSpacing: Style.trackingHeader
            textColor: Style.fgPrimary
        }

        Rectangle {
            visible: root.showAction && root.actionText !== ""
            implicitWidth: actionLbl.implicitWidth + Style.s(12)
            implicitHeight: Style.s(20)
            color: actionMa.containsMouse ? Style.accentSweep : "transparent"
            border.width: Style.borderWidth
            border.color: Style.borderNormal

            Behavior on color { ColorAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }

            Text {
                id: actionLbl
                anchors.centerIn: parent
                text: root.actionText
                color: actionMa.containsMouse ? Style.fgInverted : Style.fgPrimary
                font {
                    family: Style.fontHeader
                    pixelSize: Style.s(9)
                    letterSpacing: Style.trackingLabel
                }
            }

            MouseArea {
                id: actionMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.actionClicked()
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.borderWidth
        color: Style.borderNormal
    }
}
