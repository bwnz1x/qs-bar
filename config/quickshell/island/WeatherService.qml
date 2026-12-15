pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Cached live weather via wttr.in JSON API with graceful offline fallback.
Singleton {
    id: root

    property bool available: false
    property bool loading: false
    property string tempC: ""
    property string feelsLikeC: ""
    property string condition: ""
    property string location: ""
    property string icon: "\uf0c2"

    function codeToIcon(code) {
        const c = parseInt(code) || 0
        if (c === 113) return "\uf185"                          // Sunny / Clear
        if (c === 116) return "\uf6c4"                          // Partly cloudy
        if (c === 119 || c === 122) return "\uf0c2"             // Cloudy / Overcast
        if (c === 143 || c === 248 || c === 260) return "\uf75f"// Fog / Mist
        if ((c >= 176 && c <= 200) || (c >= 263 && c <= 314) || (c >= 353 && c <= 359)) return "\uf0e9" // Rain / Drizzle
        if ((c >= 227 && c <= 230) || (c >= 317 && c <= 338) || (c >= 362 && c <= 377)) return "\uf2dc" // Snow / Sleet
        if (c >= 386 && c <= 395) return "\uf0e7"               // Thunderstorm
        return "\uf0c2"
    }

    Process {
        id: weatherProc
        command: ["curl", "-sf", "--max-time", "6", "https://wttr.in/?format=j1"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                const raw = text.trim()
                if (!raw) return
                try {
                    const data = JSON.parse(raw)
                    const cur = data?.current_condition?.[0]
                    if (!cur) return
                    root.tempC = cur.temp_C ?? ""
                    root.feelsLikeC = cur.FeelsLikeC ?? ""
                    root.condition = cur.weatherDesc?.[0]?.value ?? ""
                    root.icon = root.codeToIcon(cur.weatherCode)
                    const area = data?.nearest_area?.[0]?.areaName?.[0]?.value ?? ""
                    root.location = area
                    root.available = root.tempC !== ""
                } catch (e) {}
            }
        }
        onExited: code => {
            if (code !== 0) root.loading = false
        }
    }

    function refresh() {
        if (weatherProc.running) return
        loading = true
        weatherProc.running = true
    }

    // Refresh every 20 minutes and shortly after startup
    Timer {
        interval: 20 * 60 * 1000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }
    Timer {
        interval: 2500
        running: true
        onTriggered: root.refresh()
    }
}
