import QtQuick

// Static procedural YoRHa scanline + faint tactical grid overlay.
// Painted once per resize; zero timers, zero continuous repaints, zero shaders.
Canvas {
    id: overlay

    property int scanlineStep: 4
    property int gridStep: 48
    property real scanlineOpacity: 0.032
    property real gridOpacity: 0.04

    smooth: false
    antialiasing: false
    renderStrategy: Canvas.Cooperative

    onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)

        // Faint horizontal scanlines (warm beige ink)
        ctx.fillStyle = Qt.rgba(0.855, 0.831, 0.733, scanlineOpacity)
        for (let y = 0; y < height; y += scanlineStep) {
            ctx.fillRect(0, y, width, 1)
        }

        // Subtle tactical grid
        ctx.fillStyle = Qt.rgba(0.855, 0.831, 0.733, gridOpacity)
        for (let gx = 0; gx < width; gx += gridStep) {
            ctx.fillRect(gx, 0, 1, height)
        }
        for (let gy = 0; gy < height; gy += gridStep) {
            ctx.fillRect(0, gy, width, 1)
        }
    }

    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
}
