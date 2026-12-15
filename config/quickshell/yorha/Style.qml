pragma Singleton
import QtQuick
import Quickshell

Singleton {
    // Global UI scale factor (1.0 = standard 100%, 1.25 = 125%, 1.5 = 150%, etc.)
    property real scale: 1.0

    // Live theme mode: true = Bunker Dark (#181714), false = Classic YoRHa Menu Beige (#DAD4BB)
    property bool darkMode: true

    function s(val) {
        if (val === 0) return 0
        const r = Math.round(val * scale)
        return r === 0 && val > 0 ? 1 : r
    }

    // -------------------------------------------------------------------------
    // YoRHa OS Typography (matches NierLogin FOT-Rodin Pro hierarchy)
    // -------------------------------------------------------------------------
    readonly property string font: {
        const f = Qt.fontFamilies()
        for (const c of ["FOT-Rodin Pro", "FOT-Rodin Pro DB", "Noto Sans", "Inter", "Cantarell"])
            if (f.includes(c)) return c
        return "sans-serif"
    }
    readonly property string fontHeader: {
        const f = Qt.fontFamilies()
        for (const c of ["FOT-Rodin Pro DB", "FOT-Rodin Pro", "Noto Sans", "Inter", "Cantarell"])
            if (f.includes(c)) return c
        return "sans-serif"
    }
    readonly property string iconFont: "MesloLGM Nerd Font Propo"

    // Letter spacing (YoRHa tactical tracking)
    readonly property real trackingHeader: 2.0
    readonly property real trackingButton: 1.6
    readonly property real trackingLabel: 1.2
    readonly property real trackingBody: 0.4

    // -------------------------------------------------------------------------
    // YoRHa Palette (Bunker Dark <-> Classic Beige)
    // -------------------------------------------------------------------------
    readonly property color bgBase: darkMode ? "#181714" : "#DAD4BB"
    readonly property color fgPrimary: darkMode ? "#DAD4BB" : "#454138"
    readonly property color fgSecondary: darkMode ? "#D1CDB7" : "#575247"
    readonly property color fgInverted: darkMode ? "#181714" : "#DAD4BB"
    readonly property color fgMuted: darkMode ? "#9C9683" : "#7A7463"
    readonly property color accentSweep: darkMode ? "#DAD4BB" : "#454138"
    readonly property color alert: "#CD664D"

    // Semantic aliases
    readonly property color bg: darkMode
        ? Qt.rgba(0.078, 0.075, 0.067, 0.90)
        : Qt.rgba(0.855, 0.831, 0.733, 0.94)
    readonly property color text: fgPrimary
    readonly property color dim: fgMuted
    readonly property color track: darkMode
        ? Qt.rgba(0.855, 0.831, 0.733, 0.16)
        : Qt.rgba(0.271, 0.255, 0.220, 0.18)
    readonly property color green: darkMode ? "#9BB388" : "#4F6B43"
    readonly property color orange: darkMode ? "#C8A055" : "#9A6F22"
    readonly property color red: alert
    readonly property color blue: darkMode ? "#8FA8B8" : "#436073"

    // Surfaces
    readonly property color surfaceCard: darkMode
        ? Qt.rgba(0.105, 0.100, 0.090, 0.90)
        : Qt.rgba(0.855, 0.831, 0.733, 0.95)
    readonly property color surfaceCardHeader: darkMode
        ? Qt.rgba(0.855, 0.831, 0.733, 0.92)
        : Qt.rgba(0.271, 0.255, 0.220, 0.92)
    readonly property color surfaceItem: darkMode
        ? Qt.rgba(0.115, 0.110, 0.098, 0.74)
        : Qt.rgba(0.790, 0.765, 0.665, 0.78)
    readonly property color surfaceHover: darkMode
        ? Qt.rgba(0.855, 0.831, 0.733, 0.14)
        : Qt.rgba(0.271, 0.255, 0.220, 0.14)
    readonly property color surfaceInput: darkMode
        ? Qt.rgba(0.090, 0.086, 0.076, 0.84)
        : Qt.rgba(0.750, 0.725, 0.625, 0.85)
    readonly property color surfaceActiveTint: darkMode
        ? Qt.rgba(0.855, 0.831, 0.733, 0.18)
        : Qt.rgba(0.271, 0.255, 0.220, 0.18)
    readonly property color surfaceAlertTint: Qt.rgba(0.804, 0.400, 0.302, 0.22)

    // Borders & hard offset drop shadow (no blur shaders)
    readonly property color borderNormal: darkMode
        ? Qt.rgba(0.855, 0.831, 0.733, 0.44)
        : Qt.rgba(0.271, 0.255, 0.220, 0.48)
    readonly property color borderSubtle: darkMode
        ? Qt.rgba(0.855, 0.831, 0.733, 0.22)
        : Qt.rgba(0.271, 0.255, 0.220, 0.24)
    readonly property color shadowColor: Qt.rgba(0.0, 0.0, 0.0, darkMode ? 0.52 : 0.28)

    // -------------------------------------------------------------------------
    // Geometry & Animation Timings
    // -------------------------------------------------------------------------
    readonly property int radius: 0
    readonly property int borderWidth: Math.max(1, s(1))
    readonly property int shadowOffset: s(3)
    readonly property int accentStripW: Math.max(2, s(3))

    readonly property int barH: s(36)        // full-width top bar height
    readonly property int gap: s(6)          // drawer offset below top bar
    readonly property int compactH: s(34)
    readonly property int fontSize: s(12)

    readonly property int animSweep: 160
    readonly property int animTransition: 220

    // Lenovo Legion laptop controls (thermal power modes, fan monitoring)
    readonly property bool enableLegion: true
}
