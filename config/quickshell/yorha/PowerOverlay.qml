import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Native YoRHa OS [ SYSTEM // TERMINATE ] overlay matching NierLogin aesthetics.
// Wires LOCK directly to /home/bwnz1x/Documents/Vibe/NierLogin/deploy/yorha-lock.
PanelWindow {
    id: win
    required property var modelData
    screen: modelData

    visible: BarState.powerOverlayOpen || scrim.opacity > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    exclusiveZone: -1
    color: "transparent"
    WlrLayershell.namespace: "yorha-power-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: BarState.powerOverlayOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property int selectedIndex: 0

    readonly property var actions: [
        { id: "lock",     label: "LOCK UNIT",  icon: "\uf023", danger: false },
        { id: "suspend",  label: "SUSPEND",    icon: "\uf186", danger: false },
        { id: "logout",   label: "LOGOUT",     icon: "\uf2f5", danger: false },
        { id: "reboot",   label: "REBOOT",     icon: "\uf01e", danger: true  },
        { id: "shutdown", label: "SHUTDOWN",   icon: "\uf011", danger: true  }
    ]

    Process {
        id: execProc
        property var cmd: ["true"]
        command: cmd
    }

    function runAction(actionId) {
        BarState.closeAll()
        if (actionId === "lock") {
            execProc.cmd = ["sh", "-c", "if [ -x /home/bwnz1x/Documents/Vibe/NierLogin/deploy/yorha-lock ]; then /home/bwnz1x/Documents/Vibe/NierLogin/deploy/yorha-lock & else quickshell -p /home/bwnz1x/Documents/Vibe/NierLogin/lock.qml & fi"]
        } else if (actionId === "suspend") {
            execProc.cmd = ["systemctl", "suspend"]
        } else if (actionId === "logout") {
            execProc.cmd = ["sh", "-c", Compositor.isHyprland ? "hyprctl dispatch exit" : (Compositor.isNiri ? "niri msg action quit" : "loginctl terminate-user \"$USER\"")]
        } else if (actionId === "reboot") {
            execProc.cmd = ["systemctl", "reboot"]
        } else if (actionId === "shutdown") {
            execProc.cmd = ["systemctl", "poweroff"]
        }
        execProc.running = true
    }

    // Translucent dark scrim
    Rectangle {
        id: scrim
        anchors.fill: parent
        opacity: BarState.powerOverlayOpen ? 1.0 : 0.0
        color: Qt.rgba(0.05, 0.048, 0.042, 0.72)

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        MouseArea {
            anchors.fill: parent
            enabled: BarState.powerOverlayOpen
            onClicked: BarState.closeAll()
        }
    }

    // Keyboard navigation (Up/Down/Enter/Esc)
    Item {
        anchors.fill: parent
        focus: BarState.powerOverlayOpen
        Keys.onEscapePressed: BarState.closeAll()
        Keys.onUpPressed: win.selectedIndex = (win.selectedIndex - 1 + win.actions.length) % win.actions.length
        Keys.onDownPressed: win.selectedIndex = (win.selectedIndex + 1) % win.actions.length
        Keys.onReturnPressed: win.runAction(win.actions[win.selectedIndex].id)
        Keys.onEnterPressed: win.runAction(win.actions[win.selectedIndex].id)
    }

    // Hard offset drop shadow
    Rectangle {
        x: modal.x + Style.s(5)
        y: modal.y + Style.s(5)
        width: modal.width
        height: modal.height
        opacity: modal.opacity
        color: Style.shadowColor
    }

    Rectangle {
        id: modal
        anchors.centerIn: parent
        anchors.verticalCenterOffset: BarState.powerOverlayOpen ? 0 : Style.s(-10)
        width: Style.s(320)
        height: modalCol.implicitHeight + Style.s(36)
        opacity: BarState.powerOverlayOpen ? 1.0 : 0.0
        color: Style.surfaceCard
        border.width: Style.borderWidth
        border.color: Style.borderNormal
        clip: true

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }

        ScanlineOverlay { anchors.fill: parent }

        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: Style.s(4)
            color: Style.fgPrimary
            z: 5
        }

        ColumnLayout {
            id: modalCol
            anchors {
                top: parent.top; left: parent.left; right: parent.right
                topMargin: Style.s(18); leftMargin: Style.s(20); rightMargin: Style.s(18)
            }
            spacing: Style.s(10)

            YorhaHeader {
                Layout.fillWidth: true
                title: "[ SYSTEM // TERMINATE ]"
                active: BarState.powerOverlayOpen
                showAction: true
                actionText: "ESC"
                onActionClicked: BarState.closeAll()
            }

            Repeater {
                model: win.actions
                delegate: Rectangle {
                    id: btn
                    required property var modelData
                    required property int index
                    readonly property bool isHi: btnMa.containsMouse || win.selectedIndex === index

                    Layout.fillWidth: true
                    Layout.preferredHeight: Style.s(38)
                    color: Style.surfaceItem
                    border.width: Style.borderWidth
                    border.color: isHi ? (modelData.danger ? Style.red : Style.fgPrimary) : Style.borderSubtle
                    clip: true

                    // Left-to-right YoRHa sweep bar
                    Rectangle {
                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                        width: btn.isHi ? parent.width : 0
                        color: btn.modelData.danger ? Style.red : Style.accentSweep
                        Behavior on width { NumberAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Style.s(12); anchors.rightMargin: Style.s(12)
                        spacing: Style.s(10)

                        Rectangle {
                            Layout.preferredWidth: Style.s(7); Layout.preferredHeight: Style.s(7)
                            color: btn.isHi ? (btn.modelData.danger ? Style.fgPrimary : Style.fgInverted) : "transparent"
                            border.width: Style.borderWidth
                            border.color: btn.isHi ? (btn.modelData.danger ? Style.fgPrimary : Style.fgInverted) : Style.fgPrimary
                        }

                        Text {
                            text: btn.modelData.icon
                            color: btn.isHi ? (btn.modelData.danger ? Style.fgPrimary : Style.fgInverted)
                                 : (btn.modelData.danger ? Style.red : Style.fgPrimary)
                            font { family: Style.iconFont; pixelSize: Style.s(12) }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: btn.modelData.label
                            color: btn.isHi ? (btn.modelData.danger ? Style.fgPrimary : Style.fgInverted) : Style.fgPrimary
                            font { family: Style.fontHeader; pixelSize: Style.s(11); letterSpacing: Style.trackingHeader }
                        }
                    }

                    MouseArea {
                        id: btnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: win.selectedIndex = btn.index
                        onClicked: win.runAction(btn.modelData.id)
                    }
                }
            }
        }
    }
}
