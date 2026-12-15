import QtQuick
import QtQuick.Layouts

// Compact Apple-styled monthly calendar grid for the Dashboard deck.
Rectangle {
    id: root
    radius: Style.s(14)
    color: "#1c1c1e"
    implicitHeight: calCol.implicitHeight + Style.s(16)

    property date today: new Date()
    property int displayYear: today.getFullYear()
    property int displayMonth: today.getMonth()

    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var dayHeaders: ["S", "M", "T", "W", "T", "F", "S"]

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

    // Builds 42 cells (6 weeks x 7 days) or 35 cells if the month fits in 5 rows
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
            margins: Style.s(8)
        }
        spacing: Style.s(4)

        // Header: <  Month Year  >
        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(6)

            Rectangle {
                width: Style.s(22); height: Style.s(22); radius: Style.s(6)
                color: prevMa.containsMouse ? "#2c2c2e" : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: "\uf053"
                    color: Style.dim
                    font { family: Style.iconFont; pixelSize: Style.s(10) }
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
                text: root.monthNames[root.displayMonth] + " " + root.displayYear
                color: Style.text
                font { family: Style.font; pixelSize: Style.s(11); weight: Font.DemiBold }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.jumpToday()
                }
            }

            Rectangle {
                width: Style.s(22); height: Style.s(22); radius: Style.s(6)
                color: nextMa.containsMouse ? "#2c2c2e" : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: "\uf054"
                    color: Style.dim
                    font { family: Style.iconFont; pixelSize: Style.s(10) }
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
                    color: Style.dim
                    font { family: Style.font; pixelSize: Style.s(9); weight: Font.Bold }
                }
            }

            Repeater {
                model: root.cells
                delegate: Item {
                    id: cell
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: Style.s(19)

                    Rectangle {
                        anchors.centerIn: parent
                        width: Style.s(20); height: Style.s(18)
                        radius: Style.s(9)
                        color: cell.modelData.isToday ? Style.text : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: cell.modelData.day
                            color: cell.modelData.isToday ? Style.bg
                                 : cell.modelData.inMonth ? Style.text : "#48484a"
                            font {
                                family: Style.font
                                pixelSize: Style.s(10)
                                weight: cell.modelData.isToday ? Font.Bold : Font.Medium
                            }
                        }
                    }
                }
            }
        }
    }
}
