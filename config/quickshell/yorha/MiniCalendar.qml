import QtQuick
import QtQuick.Layouts

// YoRHa OS tactical monthly calendar grid.
Rectangle {
    id: root
    radius: Style.radius
    color: Style.surfaceItem
    border.width: Style.borderWidth
    border.color: Style.borderSubtle
    implicitHeight: calCol.implicitHeight + Style.s(14)

    property date today: new Date()
    property int displayYear: today.getFullYear()
    property int displayMonth: today.getMonth()

    readonly property var monthNames: [
        "JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
        "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"
    ]
    readonly property var dayHeaders: ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]

    function stepMonth(delta) {
        let m = displayMonth + delta
        let y = displayYear
        if (m < 0) { m = 11; y -= 1 }
        else if (m > 11) { m = 0; y += 1 }
        displayMonth = m
        displayYear = y
    }

    function jumpToday() {
        const now = new Date()
        today = now
        displayYear = now.getFullYear()
        displayMonth = now.getMonth()
    }

    readonly property var cells: {
        const firstDay = new Date(displayYear, displayMonth, 1).getDay()
        const daysInMonth = new Date(displayYear, displayMonth + 1, 0).getDate()
        const prevMonthDays = new Date(displayYear, displayMonth, 0).getDate()
        const totalCells = (firstDay + daysInMonth) > 35 ? 42 : 35
        const tY = today.getFullYear(), tM = today.getMonth(), tD = today.getDate()

        const list = []
        for (let i = 0; i < totalCells; i++) {
            let dayNum, inMonth
            if (i < firstDay) {
                dayNum = prevMonthDays - firstDay + 1 + i
                inMonth = false
            } else if (i >= firstDay + daysInMonth) {
                dayNum = i - (firstDay + daysInMonth) + 1
                inMonth = false
            } else {
                dayNum = i - firstDay + 1
                inMonth = true
            }
            const isToday = inMonth && displayYear === tY && displayMonth === tM && dayNum === tD
            list.push({ day: dayNum, inMonth: inMonth, isToday: isToday })
        }
        return list
    }

    ColumnLayout {
        id: calCol
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Style.s(7)
        }
        spacing: Style.s(4)

        // Header: <  MONTH YYYY  >
        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(6)

            Rectangle {
                width: Style.s(22); height: Style.s(20); radius: Style.radius
                color: prevMa.containsMouse ? Style.accentSweep : "transparent"
                border.width: Style.borderWidth
                border.color: prevMa.containsMouse ? Style.fgPrimary : Style.borderSubtle
                Text {
                    anchors.centerIn: parent
                    text: "\uf053"
                    color: prevMa.containsMouse ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.iconFont; pixelSize: Style.s(9) }
                }
                MouseArea {
                    id: prevMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stepMonth(-1)
                }
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.monthNames[root.displayMonth] + " // " + root.displayYear
                color: Style.fgPrimary
                font {
                    family: Style.fontHeader
                    pixelSize: Style.s(10)
                    letterSpacing: Style.trackingHeader
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.jumpToday()
                }
            }

            Rectangle {
                width: Style.s(22); height: Style.s(20); radius: Style.radius
                color: nextMa.containsMouse ? Style.accentSweep : "transparent"
                border.width: Style.borderWidth
                border.color: nextMa.containsMouse ? Style.fgPrimary : Style.borderSubtle
                Text {
                    anchors.centerIn: parent
                    text: "\uf054"
                    color: nextMa.containsMouse ? Style.fgInverted : Style.fgPrimary
                    font { family: Style.iconFont; pixelSize: Style.s(9) }
                }
                MouseArea {
                    id: nextMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stepMonth(1)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.borderWidth
            color: Style.borderSubtle
        }

        // Weekday labels + day grid
        GridLayout {
            Layout.fillWidth: true
            columns: 7
            rowSpacing: Style.s(2)
            columnSpacing: 0

            Repeater {
                model: root.dayHeaders
                delegate: Text {
                    required property string modelData
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: Style.fgMuted
                    font {
                        family: Style.fontHeader
                        pixelSize: Style.s(8)
                        letterSpacing: Style.trackingLabel
                    }
                }
            }

            Repeater {
                model: root.cells
                delegate: Item {
                    id: cell
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: Style.s(18)

                    Rectangle {
                        anchors.centerIn: parent
                        width: Style.s(22); height: Style.s(16)
                        radius: Style.radius
                        color: cell.modelData.isToday ? Style.fgPrimary : "transparent"
                        border.width: cell.modelData.isToday ? Style.borderWidth : 0
                        border.color: Style.fgPrimary

                        Text {
                            anchors.centerIn: parent
                            text: cell.modelData.day
                            color: cell.modelData.isToday ? Style.fgInverted
                                 : cell.modelData.inMonth ? Style.fgPrimary : Qt.rgba(0.612, 0.588, 0.514, 0.35)
                            font {
                                family: cell.modelData.isToday ? Style.fontHeader : Style.font
                                pixelSize: Style.s(10)
                            }
                        }
                    }
                }
            }
        }
    }
}
