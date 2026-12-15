import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// Compact dynamic island pill for background system tray icons (e.g. Vesktop, Steam, etc.)
Rectangle {
    id: root
    required property var parentWindow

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
    height: Style.compactH
    width: hasItems ? trayRow.width + Style.s(20) : 0
    radius: Style.s(12)
    color: Style.bg
    clip: true

    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

    Row {
        id: trayRow
        anchors.centerIn: parent
        spacing: Style.s(4)

        Repeater {
            id: trayRepeater
            model: SystemTray.items

            delegate: Rectangle {
                id: iconBtn
                required property SystemTrayItem modelData

                width: Style.s(24)
                height: Style.s(24)
                radius: Style.s(7)
                color: (trayMa.containsMouse || (root.menuOpen && root.activeItem === iconBtn.modelData))
                       ? "#2c2c2e" : "transparent"

                Behavior on color { ColorAnimation { duration: 120 } }

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: Style.s(16)
                    source: iconBtn.modelData ? iconBtn.modelData.icon : ""
                    mipmap: true
                }

                // Subtle attention indicator dot
                Rectangle {
                    visible: iconBtn.modelData && iconBtn.modelData.status === Status.NeedsAttention
                    width: Math.max(4, Style.s(5))
                    height: width
                    radius: width / 2
                    color: Style.orange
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

        implicitWidth: Math.max(Style.s(180), menuCard.implicitWidth)
        implicitHeight: Math.max(Style.s(36), menuCard.implicitHeight)

        onClosed: root.closeMenu()

        Rectangle {
            id: menuCard
            implicitWidth: Math.max(Style.s(180), Math.min(Style.s(280), menuCol.implicitWidth + Style.s(12)))
            implicitHeight: menuCol.implicitHeight + Style.s(12)
            width: implicitWidth
            height: implicitHeight
            radius: Style.s(14)
            color: Style.bg
            border.color: "#2c2c2e"
            border.width: Math.max(1, Style.s(1))

            ColumnLayout {
                id: menuCol
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: Style.s(6)
                }
                spacing: Style.s(2)

                // Back button when inside a submenu
                Rectangle {
                    visible: root.menuStack.length > 1
                    Layout.fillWidth: true
                    implicitHeight: Style.s(28)
                    radius: Style.s(8)
                    color: backMa.containsMouse ? "#2c2c2e" : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Style.s(8)
                        anchors.rightMargin: Style.s(8)
                        spacing: Style.s(8)

                        Text {
                            text: "\uf053"
                            color: Style.dim
                            font { family: Style.iconFont; pixelSize: Style.s(10) }
                        }
                        Text {
                            text: "Back"
                            color: Style.dim
                            font { family: Style.font; pixelSize: Style.s(12); weight: Font.Medium }
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: backMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.menuStack.length > 1) {
                                root.menuStack = root.menuStack.slice(0, root.menuStack.length - 1)
                            }
                        }
                    }
                }

                Rectangle {
                    visible: root.menuStack.length > 1
                    Layout.fillWidth: true
                    Layout.leftMargin: Style.s(6)
                    Layout.rightMargin: Style.s(6)
                    Layout.topMargin: Style.s(2)
                    Layout.bottomMargin: Style.s(2)
                    implicitHeight: Math.max(1, Style.s(1))
                    color: "#2c2c2e"
                }

                Repeater {
                    model: menuOpener.children

                    delegate: Item {
                        id: entryItem
                        required property QsMenuEntry modelData

                        Layout.fillWidth: true
                        implicitHeight: modelData.isSeparator ? Style.s(9) : Style.s(28)
                        implicitWidth: modelData.isSeparator ? Style.s(160) : entryRow.implicitWidth + Style.s(16)

                        // Separator
                        Rectangle {
                            visible: entryItem.modelData.isSeparator
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: Style.s(6)
                            anchors.rightMargin: Style.s(6)
                            height: Math.max(1, Style.s(1))
                            color: "#2c2c2e"
                        }

                        // Menu item row
                        Rectangle {
                            visible: !entryItem.modelData.isSeparator
                            anchors.fill: parent
                            radius: Style.s(8)
                            color: (entryMa.containsMouse && entryItem.modelData.enabled) ? "#2c2c2e" : "transparent"

                            RowLayout {
                                id: entryRow
                                anchors.fill: parent
                                anchors.leftMargin: Style.s(8)
                                anchors.rightMargin: Style.s(8)
                                spacing: Style.s(8)

                                // Checkbox / Radio indicator
                                Text {
                                    visible: entryItem.modelData.buttonType !== QsMenuButtonType.None
                                    text: entryItem.modelData.checkState === Qt.Checked
                                          ? (entryItem.modelData.buttonType === QsMenuButtonType.RadioButton ? "\uf192" : "\uf00c")
                                          : (entryItem.modelData.buttonType === QsMenuButtonType.RadioButton ? "\uf10c" : "")
                                    color: entryItem.modelData.checkState === Qt.Checked ? "#0a84ff" : Style.dim
                                    font { family: Style.iconFont; pixelSize: Style.s(11) }
                                    Layout.preferredWidth: Style.s(14)
                                    horizontalAlignment: Text.AlignHCenter
                                }

                                // Optional entry icon
                                IconImage {
                                    visible: entryItem.modelData.icon !== ""
                                    implicitSize: Style.s(14)
                                    source: entryItem.modelData.icon
                                    mipmap: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: entryItem.modelData.text.replace(/&&/g, "\x00").replace(/&/g, "").replace(/\x00/g, "&")
                                    color: entryItem.modelData.enabled ? Style.text : Style.dim
                                    elide: Text.ElideRight
                                    font { family: Style.font; pixelSize: Style.s(12); weight: Font.Medium }
                                }

                                // Submenu chevron
                                Text {
                                    visible: entryItem.modelData.hasChildren
                                    text: "\uf054"
                                    color: Style.dim
                                    font { family: Style.iconFont; pixelSize: Style.s(10) }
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
