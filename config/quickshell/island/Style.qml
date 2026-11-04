pragma Singleton
import QtQuick
import Quickshell

Singleton {
    // Global UI scale factor (1.0 = standard 100%, 1.25 = 125%, 1.5 = 150%, etc.)
    property real scale: 1.0

    function s(val) {
        if (val === 0) return 0
        const r = Math.round(val * scale)
        return r === 0 && val > 0 ? 1 : r
    }

    // picks the most Apple-looking font you have installed
    readonly property string font: {
        const f = Qt.fontFamilies()
        for (const c of ["SF Pro Display", "SF Pro Text", "Inter", "Inter Display", "Noto Sans", "Cantarell"])
            if (f.includes(c)) return c
        return "sans-serif"
    }
    readonly property string iconFont: "MesloLGM Nerd Font Propo"

    readonly property color bg: "#000000"
    readonly property color text: "#ffffff"
    readonly property color dim: "#8e8e93"
    readonly property color track: "#3a3a3c"
    readonly property color green: "#30d158"
    readonly property color orange: "#ff9f0a"
    readonly property color red: "#ff453a"

    readonly property int gap: s(6)          // distance from the top edge
    readonly property int compactH: s(36)    // collapsed pill height
    readonly property int fontSize: s(13)

    // Lenovo Legion laptop controls (thermal power modes, fan monitoring)
    readonly property bool enableLegion: true
}
