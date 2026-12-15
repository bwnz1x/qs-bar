import QtQuick
import Quickshell
import Quickshell.Wayland

// Shared dropdown drawer host anchored directly below TopBar.
// Smooth YoRHa fade/slide transition + click-outside & Escape dismissal.
PanelWindow {
    id: win
    required property var modelData
    screen: modelData

    readonly property bool isOpen: BarState.activeDrawer !== ""
    property string renderedDrawer: ""

    onIsOpenChanged: {
        if (isOpen) {
            renderedDrawer = BarState.activeDrawer
        }
    }
    Connections {
        target: BarState
        function onActiveDrawerChanged() {
            if (BarState.activeDrawer !== "") win.renderedDrawer = BarState.activeDrawer
        }
    }

    visible: isOpen || card.opacity > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    margins.top: Style.barH
    exclusiveZone: -1
    color: "transparent"
    WlrLayershell.namespace: "yorha-drawer-host"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        enabled: win.isOpen
        onClicked: BarState.closeAll()
    }

    Item {
        anchors.fill: parent
        focus: win.isOpen
        Keys.onEscapePressed: BarState.closeAll()
    }

    readonly property int drawerWidth: {
        switch (renderedDrawer) {
            case "sys":   return Style.s(350)
            case "dash":  return Style.s(420)
            case "media": return Style.s(404)
            case "clip":  return Style.s(380)
            case "ctrl":  return Style.s(376)
            default:      return Style.s(360)
        }
    }

    readonly property bool centerAligned: renderedDrawer === "dash" || renderedDrawer === "media"

    // Hard offset drop shadow (fades with card)
    Rectangle {
        x: card.x + Style.shadowOffset
        y: card.y + Style.shadowOffset
        width: card.width
        height: card.height
        opacity: card.opacity
        color: Style.shadowColor
    }

    Rectangle {
        id: card
        y: win.isOpen ? Style.gap : Style.gap - Style.s(8)
        x: win.centerAligned
           ? Math.round((parent.width - width) / 2)
           : parent.width - width - Style.s(12)
        width: win.drawerWidth
        height: contentStack.implicitHeight + Style.s(26)
        opacity: win.isOpen ? 1.0 : 0.0
        color: Style.surfaceCard
        border.width: Style.borderWidth
        border.color: Style.borderNormal
        clip: true

        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }

        ScanlineOverlay {
            anchors.fill: parent
        }

        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: Style.accentStripW
            color: Style.fgPrimary
            z: 5
        }

        Item {
            id: contentStack
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                topMargin: Style.s(13)
                leftMargin: Style.s(16)
                rightMargin: Style.s(14)
            }
            height: implicitHeight
            implicitHeight: {
                if (sysD.visible)   return sysD.implicitHeight
                if (dashD.visible)  return dashD.implicitHeight
                if (mediaD.visible) return mediaD.implicitHeight
                if (clipD.visible)  return clipD.implicitHeight
                if (ctrlD.visible)  return ctrlD.implicitHeight
                return Style.s(120)
            }

            SysDrawer   { id: sysD;   anchors.left: parent.left; anchors.right: parent.right; visible: win.renderedDrawer === "sys" }
            DashDrawer  { id: dashD;  anchors.left: parent.left; anchors.right: parent.right; visible: win.renderedDrawer === "dash" }
            MediaDrawer { id: mediaD; anchors.left: parent.left; anchors.right: parent.right; visible: win.renderedDrawer === "media" }
            ClipDrawer  { id: clipD;  anchors.left: parent.left; anchors.right: parent.right; visible: win.renderedDrawer === "clip" }
            CtrlDrawer  { id: ctrlD;  anchors.left: parent.left; anchors.right: parent.right; visible: win.renderedDrawer === "ctrl" }
        }
    }
}
