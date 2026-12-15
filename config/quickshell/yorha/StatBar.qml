import QtQuick
import QtQuick.Layouts

// Tactical YoRHa telemetry bar row: ■ LABEL + value on top, crisp 0px bordered bar below.
ColumnLayout {
    id: root
    property string icon: ""
    property string label: ""
    property string value: ""
    property string detail: ""        // optional extra line under the bar
    property real fraction: 0         // 0..1
    property color barColor: Style.fgPrimary

    spacing: Style.s(4)

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.s(7)

        Rectangle {
            Layout.preferredWidth: Style.s(5)
            Layout.preferredHeight: Style.s(5)
            color: root.barColor
            Behavior on color { ColorAnimation { duration: 250 } }
        }

        Text {
            visible: root.icon !== ""
            Layout.preferredWidth: Style.s(14)
            horizontalAlignment: Text.AlignHCenter
            text: root.icon
            color: root.barColor
            font { family: Style.iconFont; pixelSize: Style.s(11) }
            Behavior on color { ColorAnimation { duration: 250 } }
        }

        Text {
            text: root.label.toUpperCase()
            color: Style.fgMuted
            font {
                family: Style.fontHeader
                pixelSize: Style.s(10)
                letterSpacing: Style.trackingLabel
            }
        }

        Item { Layout.fillWidth: true }

        Text {
            text: root.value
            color: Style.fgPrimary
            font {
                family: Style.fontHeader
                pixelSize: Style.s(11)
                letterSpacing: Style.trackingBody
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        height: Style.s(8)
        radius: Style.radius
        color: Style.surfaceItem
        border.width: Style.borderWidth
        border.color: Style.borderSubtle

        Rectangle {
            x: Style.s(1)
            y: Style.s(1)
            height: Math.max(1, parent.height - Style.s(2))
            radius: Style.radius
            width: Math.max(0, (parent.width - Style.s(2)) * Math.max(0, Math.min(1, root.fraction)))
            color: root.barColor
            Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 250 } }
        }
    }

    Text {
        visible: root.detail !== ""
        Layout.fillWidth: true
        text: root.detail.toUpperCase()
        color: Style.fgMuted
        font {
            family: Style.font
            pixelSize: Style.s(10)
            letterSpacing: Style.trackingBody
        }
    }
}
