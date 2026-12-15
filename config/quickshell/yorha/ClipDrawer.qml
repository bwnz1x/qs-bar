import QtQuick
import QtQuick.Layouts

// [ DATA // CLIPBOARD ] dropdown drawer powered by cliphist + wl-copy.
ColumnLayout {
    id: root
    spacing: Style.s(10)

    YorhaHeader {
        Layout.fillWidth: true
        title: "[ DATA // CLIPBOARD ]"
        showAction: BarState.clipboardItems.length > 0
        actionText: "WIPE"
        onActionClicked: BarState.wipeClipboard()
    }

    Item {
        visible: BarState.clipboardItems.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Style.s(120)

        Column {
            anchors.centerIn: parent
            spacing: Style.s(8)
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "\uf0ea"
                color: Style.fgMuted
                font { family: Style.iconFont; pixelSize: Style.s(22) }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: BarState.clipboardLoading ? "READING BUFFER..." : "CLIPBOARD BUFFER EMPTY"
                color: Style.fgMuted
                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingHeader }
            }
        }
    }

    ListView {
        visible: BarState.clipboardItems.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Style.s(300)
        clip: true
        spacing: Style.s(4)
        model: BarState.clipboardItems

        delegate: Rectangle {
            id: clipRow
            required property var modelData
            width: ListView.view.width
            height: Style.s(34)
            color: clipMa.containsMouse ? Style.surfaceHover : Style.surfaceItem
            border.width: Style.borderWidth
            border.color: clipMa.containsMouse ? Style.fgPrimary : Style.borderSubtle
            clip: true

            Behavior on color { ColorAnimation { duration: Style.animSweep } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(6)
                spacing: Style.s(8)

                Rectangle {
                    Layout.preferredWidth: Style.s(4); Layout.preferredHeight: Style.s(4)
                    color: clipMa.containsMouse ? Style.fgPrimary : Style.fgMuted
                }

                Text {
                    Layout.fillWidth: true
                    text: clipRow.modelData.preview
                    color: Style.fgPrimary
                    font { family: Style.font; pixelSize: Style.s(11) }
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Rectangle {
                    Layout.preferredWidth: Style.s(20); Layout.preferredHeight: Style.s(20)
                    color: delMa.containsMouse ? Style.red : "transparent"
                    opacity: (clipMa.containsMouse || delMa.containsMouse) ? 1.0 : 0.4

                    Text {
                        anchors.centerIn: parent
                        text: "\uf00d"
                        color: delMa.containsMouse ? Style.fgPrimary : Style.fgMuted
                        font { family: Style.iconFont; pixelSize: Style.s(9) }
                    }
                    MouseArea {
                        id: delMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BarState.deleteClipboardItem(clipRow.modelData)
                    }
                }
            }

            MouseArea {
                id: clipMa
                anchors.fill: parent
                z: -1
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: BarState.copyClipboardItem(clipRow.modelData)
            }
        }
    }
}
