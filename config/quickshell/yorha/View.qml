import QtQuick

// Fixed-size content page centred in a YoRHa module.
// Uses a crisp terminal fade + subtle vertical slide instead of iOS zoom-scale.
Item {
    property bool active: false

    anchors.centerIn: parent
    anchors.verticalCenterOffset: active ? 0 : Style.s(4)
    opacity: active ? 1 : 0
    visible: opacity > 0.01
    enabled: active

    Behavior on opacity { NumberAnimation { duration: Style.animTransition; easing.type: Easing.OutCubic } }
    Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Style.animTransition; easing.type: Easing.OutCubic } }
}
