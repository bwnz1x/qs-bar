import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// Inline YoRHa system tray strip for the full-width top bar.
Item {
    id: root

    readonly property int itemCount: trayRepeater.count
    readonly property bool hasItems: itemCount > 0

    property var activeItem: null
    property var activeAnchorItem: null
    property var menuStack: []
    readonly property bool menuOpen: activeItem !== null && menuStack.length > 0
    readonly property var currentMenu: menuStack.length > 0 ? menuStack[menuStack.length - 1] : null

    function openMenu(item, anchorItem) {
        if (!item || !item.menu) return
        if (menuOpen && activeItem === item) {
            closeMenu()
            return
        }
        BarState.closeAll()
        activeItem = item
        activeAnchorItem = anchorItem
        menuStack = [item.menu]
    }

    function closeMenu() {
        menuStack = []
        activeItem = null
        activeAnchorItem = null
    }

    visible: hasItems
    implicitHeight: Style.s(24)
    implicitWidth: hasItems ? trayRow.implicitWidth + Style.s(8) : 0

    Row {
        id: trayRow
        anchors.centerIn: parent
        spacing: Style.s(3)

        Repeater {
            id: trayRepeater
            model: SystemTray.items

            delegate: Rectangle {
                id: iconBtn
                required property SystemTrayItem modelData

                width: Style.s(22)
                height: Style.s(22)
                radius: Style.radius
                color: (trayMa.containsMouse || (root.menuOpen && root.activeItem === iconBtn.modelData))
                       ? Style.surfaceHover : "transparent"
                border.width: (trayMa.containsMouse || (root.menuOpen && root.activeItem === iconBtn.modelData))
                              ? Style.borderWidth : 0
                border.color: Style.borderNormal

                Behavior on color { ColorAnimation { duration: Style.animSweep } }

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: Style.s(14)
                    source: iconBtn.modelData ? iconBtn.modelData.icon : ""
                    mipmap: true
                }

                Rectangle {
                    visible: iconBtn.modelData && iconBtn.modelData.status === Status.NeedsAttention
                    width: Math.max(4, Style.s(4))
                    height: width
                    color: Style.red
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Style.s(1)
                }

                MouseArea {
                    id: trayMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor

                    onClicked: mouse => {
                        if (!iconBtn.modelData) return
                        if (mouse.button === Qt.RightButton) {
                            root.openMenu(iconBtn.modelData, iconBtn)
                        } else if (mouse.button === Qt.MiddleButton) {
                            iconBtn.modelData.secondaryActivate()
                        } else if (mouse.button === Qt.LeftButton) {
                            if (iconBtn.modelData.onlyMenu) {
                                root.openMenu(iconBtn.modelData, iconBtn)
                            } else {
                                root.closeMenu()
                                iconBtn.modelData.activate()
                            }
                        }
                    }

                    onWheel: wheel => {
                        if (!iconBtn.modelData) return
                        const horizontal = Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y)
                        const delta = horizontal ? wheel.angleDelta.x : wheel.angleDelta.y
                        iconBtn.modelData.scroll(delta, horizontal)
                    }
                }
            }
        }
    }

    QsMenuOpener {
        id: menuOpener
        menu: root.currentMenu
    }

    PopupWindow {
        id: menuPopup
        visible: root.menuOpen && root.activeAnchorItem !== null
        grabFocus: true
        color: "transparent"

        anchor.item: root.activeAnchorItem
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        anchor.margins.top: Style.s(6)
        anchor.adjustment: PopupAdjustment.Slide

        implicitWidth: Math.max(Style.s(190), menuCard.implicitWidth + Style.shadowOffset)
        implicitHeight: Math.max(Style.s(36), menuCard.implicitHeight + Style.shadowOffset)

        onClosed: root.closeMenu()

        Rectangle {
            x: Style.shadowOffset
            y: Style.shadowOffset
            width: menuCard.width
            height: menuCard.height
            color: Style.shadowColor
        }

        Rectangle {
            id: menuCard
            implicitWidth: Math.max(Style.s(190), Math.min(Style.s(280), menuCol.implicitWidth + Style.s(12)))
            implicitHeight: menuCol.implicitHeight + Style.s(12)
            width: implicitWidth
            height: implicitHeight
            color: Style.surfaceCard
            border.color: Style.borderNormal
            border.width: Style.borderWidth
            clip: true

            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: Style.accentStripW
                color: Style.fgPrimary
                z: 5
            }

            ColumnLayout {
                id: menuCol
                anchors {
                    top: parent.top; left: parent.left; right: parent.right
                    topMargin: Style.s(6); bottomMargin: Style.s(6)
                    leftMargin: Style.s(8); rightMargin: Style.s(6)
                }
                spacing: Style.s(2)

                Rectangle {
                    visible: root.menuStack.length > 1
                    Layout.fillWidth: true
                    implicitHeight: Style.s(26)
                    color: backMa.containsMouse ? Style.accentSweep : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(8)
                        spacing: Style.s(8)
                        Text {
                            text: "\uf053"
                            color: backMa.containsMouse ? Style.fgInverted : Style.fgMuted
                            font { family: Style.iconFont; pixelSize: Style.s(10) }
                        }
                        Text {
                            text: "RETURN"
                            color: backMa.containsMouse ? Style.fgInverted : Style.fgMuted
                            font { family: Style.fontHeader; pixelSize: Style.s(10); letterSpacing: Style.trackingLabel }
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: backMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.menuStack.length > 1) root.menuStack = root.menuStack.slice(0, root.menuStack.length - 1)
                    }
                }

                Rectangle {
                    visible: root.menuStack.length > 1
                    Layout.fillWidth: true
                    implicitHeight: Style.borderWidth
                    color: Style.borderSubtle
                }

                Repeater {
                    model: menuOpener.children

                    delegate: Item {
                        id: entryItem
                        required property QsMenuEntry modelData

                        Layout.fillWidth: true
                        implicitHeight: modelData.isSeparator ? Style.s(9) : Style.s(26)
                        implicitWidth: modelData.isSeparator ? Style.s(160) : entryRow.implicitWidth + Style.s(16)

                        Rectangle {
                            visible: entryItem.modelData.isSeparator
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.leftMargin: Style.s(4); anchors.rightMargin: Style.s(4)
                            height: Style.borderWidth
                            color: Style.borderSubtle
                        }

                        Rectangle {
                            visible: !entryItem.modelData.isSeparator
                            anchors.fill: parent
                            color: "transparent"
                            clip: true

                            readonly property bool hovered: entryMa.containsMouse && entryItem.modelData.enabled

                            Rectangle {
                                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                width: parent.hovered ? parent.width : 0
                                color: Style.accentSweep
                                Behavior on width { NumberAnimation { duration: Style.animSweep; easing.type: Easing.OutCubic } }
                            }

                            RowLayout {
                                id: entryRow
                                anchors.fill: parent
                                anchors.leftMargin: Style.s(8); anchors.rightMargin: Style.s(8)
                                spacing: Style.s(8)

                                Text {
                                    visible: entryItem.modelData.buttonType !== QsMenuButtonType.None
                                    text: entryItem.modelData.checkState === Qt.Checked
                                          ? (entryItem.modelData.buttonType === QsMenuButtonType.RadioButton ? "\uf192" : "\uf00c")
                                          : (entryItem.modelData.buttonType === QsMenuButtonType.RadioButton ? "\uf10c" : "")
                                    color: parent.parent.hovered ? Style.fgInverted
                                         : (entryItem.modelData.checkState === Qt.Checked ? Style.fgPrimary : Style.fgMuted)
                                    font { family: Style.iconFont; pixelSize: Style.s(10) }
                                    Layout.preferredWidth: Style.s(14)
                                    horizontalAlignment: Text.AlignHCenter
                                }

                                IconImage {
                                    visible: entryItem.modelData.icon !== ""
                                    implicitSize: Style.s(14)
                                    source: entryItem.modelData.icon
                                    mipmap: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: entryItem.modelData.text.replace(/&&/g, "\x00").replace(/&/g, "").replace(/\x00/g, "&")
                                    color: parent.parent.hovered ? Style.fgInverted
                                         : (entryItem.modelData.enabled ? Style.fgPrimary : Style.fgMuted)
                                    elide: Text.ElideRight
                                    font { family: Style.font; pixelSize: Style.s(11); letterSpacing: Style.trackingBody }
                                }

                                Text {
                                    visible: entryItem.modelData.hasChildren
                                    text: "\uf054"
                                    color: parent.parent.hovered ? Style.fgInverted : Style.fgMuted
                                    font { family: Style.iconFont; pixelSize: Style.s(9) }
                                }
                            }

                            MouseArea {
                                id: entryMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: entryItem.modelData.enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                onClicked: {
                                    const entry = entryItem.modelData
                                    if (!entry || !entry.enabled) return
                                    if (entry.hasChildren) {
                                        root.menuStack = root.menuStack.concat([entry])
                                    } else {
                                        entry.triggered()
                                        root.closeMenu()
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
