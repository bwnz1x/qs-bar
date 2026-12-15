import QtQuick
import QtQuick.Layouts
import Quickshell

// Merged main clock drawer: [ STATUS ] (Clock, Weather, Calendar) + [ COMM ] (Notifications).
ColumnLayout {
    id: root
    spacing: Style.s(10)

    SystemClock { id: clock; precision: SystemClock.Seconds }

    // ── Top Mode Tabs (STATUS | COMM) ──
    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.s(26)
        implicitHeight: Style.s(26)
        spacing: Style.s(5)

        // STATUS Tab
        Rectangle {
            id: statusTabBtn
            readonly property bool isActive: BarState.dashTab === "status"

            Layout.fillWidth: true
            Layout.preferredHeight: Style.s(26)
            implicitHeight: Style.s(26)
            color: Style.surfaceItem
            border.width: Style.borderWidth
            border.color: (isActive || statusTabMa.containsMouse) ? Style.fgPrimary : Style.borderSubtle
            clip: true

            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: statusTabBtn.isActive ? parent.width : (statusTabMa.containsMouse ? parent.width : 0)
                color: statusTabBtn.isActive ? Style.accentSweep : Style.surfaceHover
                Behavior on width { NumberAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }
            }

            Row {
                anchors.centerIn: parent
                spacing: Style.s(6)
                Text {
                    text: "\uf017"
                    color: statusTabBtn.isActive ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.iconFont; pixelSize: Style.s(10) }
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "STATUS"
                    color: statusTabBtn.isActive ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingHeader }
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: statusTabMa
                anchors.fill: parent
                z: 10
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: BarState.dashTab = "status"
            }
        }

        // COMM Tab
        Rectangle {
            id: commTabBtn
            readonly property bool isActive: BarState.dashTab === "notif"

            Layout.fillWidth: true
            Layout.preferredHeight: Style.s(26)
            implicitHeight: Style.s(26)
            color: Style.surfaceItem
            border.width: Style.borderWidth
            border.color: (isActive || commTabMa.containsMouse) ? Style.fgPrimary : Style.borderSubtle
            clip: true

            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: commTabBtn.isActive ? parent.width : (commTabMa.containsMouse ? parent.width : 0)
                color: commTabBtn.isActive ? Style.accentSweep : Style.surfaceHover
                Behavior on width { NumberAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }
            }

            Row {
                anchors.centerIn: parent
                spacing: Style.s(6)
                Text {
                    text: "\uf0f3"
                    color: commTabBtn.isActive ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.iconFont; pixelSize: Style.s(10) }
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "COMM"
                    color: commTabBtn.isActive ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingHeader }
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: commTabMa
                anchors.fill: parent
                z: 10
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: BarState.dashTab = "notif"
            }
        }
    }

    // ── TAB 1: STATUS (Clock, Weather, Calendar) ──
    ColumnLayout {
        visible: BarState.dashTab === "status"
        Layout.fillWidth: true
        spacing: Style.s(10)

        YorhaHeader {
            Layout.fillWidth: true
            title: "[ YoRHa OS // STATUS ]"
            active: BarState.activeDrawer === "dash" && BarState.dashTab === "status"
            showAction: true
            actionText: Style.darkMode ? "BEIGE" : "DARK"
            onActionClicked: Style.darkMode = !Style.darkMode
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(10)

            ColumnLayout {
                spacing: Style.s(2)
                Text {
                    text: Qt.formatDateTime(clock.date, "HH:mm:ss")
                    color: Style.fgPrimary
                    font { family: Style.fontHeader; pixelSize: Style.s(28); letterSpacing: Style.trackingHeader }
                }
                Text {
                    text: Qt.formatDateTime(clock.date, "dddd // MMMM d").toUpperCase()
                    color: Style.fgMuted
                    font { family: Style.font; pixelSize: Style.s(10); letterSpacing: Style.trackingLabel }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: weatherRow.implicitWidth + Style.s(14)
                implicitHeight: Style.s(26)
                color: weatherMa.containsMouse ? Style.accentSweep : Style.surfaceItem
                border.width: Style.borderWidth
                border.color: Style.borderNormal

                Behavior on color { ColorAnimation { duration: Style.animSweep } }

                Row {
                    id: weatherRow
                    anchors.centerIn: parent
                    spacing: Style.s(6)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: WeatherService.icon
                        color: weatherMa.containsMouse ? Style.fgInverted
                             : (WeatherService.available ? Style.orange : Style.fgMuted)
                        font { family: Style.iconFont; pixelSize: Style.s(11) }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: WeatherService.available
                              ? (WeatherService.tempC + "°C // " + WeatherService.condition.toUpperCase())
                              : (WeatherService.loading ? "SYNCING..." : "WEATHER")
                        color: weatherMa.containsMouse ? Style.fgInverted : Style.fgPrimary
                        font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingBody }
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, Style.s(145))
                    }
                }

                MouseArea {
                    id: weatherMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: WeatherService.refresh()
                }
            }
        }

        MiniCalendar {
            Layout.fillWidth: true
            today: clock.date
        }
    }

    // ── TAB 2: COMM (Notification Center) ──
    NotifDrawer {
        visible: BarState.dashTab === "notif"
        Layout.fillWidth: true
    }
}
