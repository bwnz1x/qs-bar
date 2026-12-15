import QtQuick
import QtQuick.Layouts

// [ COMM // LOG ] dropdown drawer content.
ColumnLayout {
    id: root
    spacing: Style.s(10)

    YorhaHeader {
        Layout.fillWidth: true
        title: "[ COMM // LOG ]"
        active: root.visible
        showAction: NotificationCenter.history.length > 0
        actionText: "PURGE"
        onActionClicked: NotificationCenter.clearAll()
    }

    Item {
        visible: NotificationCenter.history.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Style.s(140)

        Column {
            anchors.centerIn: parent
            spacing: Style.s(8)
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "\uf0f3"
                color: Style.fgMuted
                font { family: Style.iconFont; pixelSize: Style.s(22) }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "NO TRANSMISSIONS LOGGED"
                color: Style.fgMuted
                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingHeader }
            }
        }
    }

    ListView {
        visible: NotificationCenter.history.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Style.s(300)
        clip: true
        spacing: Style.s(10)
        model: NotificationCenter.getGroupedNotifications()

        delegate: Column {
            id: sectionCol
            required property var modelData
            width: ListView.view.width
            spacing: Style.s(6)

            Text {
                text: "// " + sectionCol.modelData.sectionTitle.toUpperCase()
                color: Style.fgMuted
                font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingHeader }
            }

            Repeater {
                model: sectionCol.modelData.appGroups
                delegate: Column {
                    id: appGroupCol
                    required property var modelData
                    width: sectionCol.width
                    spacing: Style.s(4)

                    Row {
                        spacing: Style.s(6)
                        Image {
                            width: Style.s(13); height: Style.s(13)
                            anchors.verticalCenter: parent.verticalCenter
                            source: appGroupCol.modelData.appIcon || ""
                            fillMode: Image.PreserveAspectFit
                            visible: status === Image.Ready
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: appGroupCol.modelData.appName.toUpperCase()
                            color: Style.fgMuted
                            font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingLabel }
                        }
                    }

                    Repeater {
                        model: appGroupCol.modelData.list
                        delegate: Rectangle {
                            id: notifCard
                            required property var modelData
                            width: appGroupCol.width
                            height: notifCardCol.implicitHeight + Style.s(14)
                            color: notifMa.containsMouse ? Style.surfaceHover : Style.surfaceItem
                            border.width: Style.borderWidth
                            border.color: notifMa.containsMouse ? Style.fgPrimary : Style.borderSubtle

                            Behavior on color { ColorAnimation { duration: Style.animSweep } }

                            ColumnLayout {
                                id: notifCardCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Style.s(7) }
                                spacing: Style.s(2)

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Style.s(6)

                                    Rectangle {
                                        Layout.preferredWidth: Style.s(5); Layout.preferredHeight: Style.s(5)
                                        color: Style.fgPrimary
                                    }

                                    Text {
                                        text: notifCard.modelData.summary || "TRANSMISSION"
                                        color: Style.fgPrimary
                                        font { family: Style.fontHeader; pixelSize: Style.s(11); letterSpacing: Style.trackingBody }
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: Qt.formatDateTime(notifCard.modelData.time, "HH:mm")
                                        color: Style.fgMuted
                                        font { family: Style.fontHeader; pixelSize: Style.s(9) }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: Style.s(18); Layout.preferredHeight: Style.s(18)
                                        color: dismissMa.containsMouse ? Style.red : "transparent"
                                        opacity: (notifMa.containsMouse || dismissMa.containsMouse) ? 1.0 : 0.45
                                        Text {
                                            anchors.centerIn: parent
                                            text: "\uf00d"
                                            color: dismissMa.containsMouse ? Style.fgPrimary : Style.fgMuted
                                            font { family: Style.iconFont; pixelSize: Style.s(9) }
                                        }
                                        MouseArea {
                                            id: dismissMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: NotificationCenter.dismissNotification(notifCard.modelData)
                                        }
                                    }
                                }

                                Text {
                                    visible: (notifCard.modelData.body || "") !== ""
                                    text: notifCard.modelData.body
                                    color: Style.fgMuted
                                    font { family: Style.font; pixelSize: Style.s(11) }
                                    Layout.fillWidth: true
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: notifMa
                                anchors.fill: parent
                                z: -1
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        NotificationCenter.dismissNotification(notifCard.modelData)
                                    } else {
                                        NotificationCenter.triggerAction(notifCard.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
