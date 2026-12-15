pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Central YoRHa OS bar coordinator:
// - Single active drawer state (sys | dash | media | notif | clip | ctrl)
// - Native power overlay state
// - Hyprland active window + submap tracking
// - Cliphist clipboard history service
// - No Idle-Lock (hypridle + systemd-inhibit)
// - IPC handler for Hyprland keybinds (`qs ipc call yorha ...`)
Singleton {
    id: root

    // ───────────────────────── Drawer & Overlay State ─────────────────────────
    property string activeDrawer: ""          // "" | "sys" | "dash" | "media" | "clip" | "ctrl"
    property string dashTab: "status"         // "status" | "notif"
    property bool powerOverlayOpen: false

    function toggleDrawer(name) {
        powerOverlayOpen = false
        if (name === "notif") {
            if (activeDrawer === "dash" && dashTab === "notif") {
                activeDrawer = ""
            } else {
                dashTab = "notif"
                activeDrawer = "dash"
            }
            return
        }
        if (activeDrawer === name) {
            activeDrawer = ""
        } else {
            if (name === "dash") dashTab = "status"
            activeDrawer = name
            if (name === "clip") refreshClipboard()
        }
    }

    function openDrawer(name) {
        powerOverlayOpen = false
        if (name === "notif") {
            dashTab = "notif"
            activeDrawer = "dash"
            return
        }
        if (name === "dash") dashTab = "status"
        activeDrawer = name
        if (name === "clip") refreshClipboard()
    }

    function togglePowerOverlay() {
        activeDrawer = ""
        powerOverlayOpen = !powerOverlayOpen
    }

    function closeAll() {
        activeDrawer = ""
        powerOverlayOpen = false
    }

    // ───────────────────────── Hyprland Active Window & Submap ─────────────────────────
    property string activeWindowClass: ""
    property string activeWindowTitle: ""
    property string activeSubmap: ""

    Process {
        id: activeWinProc
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text.trim() || "{}")
                    root.activeWindowClass = (obj["class"] || obj.initialClass || "").trim()
                    root.activeWindowTitle = (obj.title || "").trim()
                } catch (e) {
                    root.activeWindowClass = ""
                    root.activeWindowTitle = ""
                }
            }
        }
    }

    Connections {
        target: Hyprland
        enabled: Compositor.isHyprland
        function onRawEvent(event) {
            const name = event.name
            if (name === "activewindow" || name === "activewindowv2" || name === "workspace" || name === "closewindow") {
                if (!activeWinProc.running) activeWinProc.running = true
            } else if (name === "submap") {
                root.activeSubmap = (event.data || "").trim()
            }
        }
    }

    Component.onCompleted: {
        if (Compositor.isHyprland && !activeWinProc.running) activeWinProc.running = true
    }

    // ───────────────────────── Clipboard History (cliphist) ─────────────────────────
    property var clipboardItems: []
    property bool clipboardLoading: false

    Process {
        id: clipListProc
        command: ["sh", "-c", "cliphist list 2>/dev/null | head -n 25"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.clipboardLoading = false
                const lines = text.split("\n").filter(l => l.trim().length > 0)
                const parsed = []
                for (let i = 0; i < lines.length; i++) {
                    const tabIdx = lines[i].indexOf("\t")
                    if (tabIdx > 0) {
                        parsed.push({
                            raw: lines[i],
                            id: lines[i].slice(0, tabIdx),
                            preview: lines[i].slice(tabIdx + 1).trim()
                        })
                    }
                }
                root.clipboardItems = parsed
            }
        }
    }

    Process {
        id: clipCopyProc
        property string rawEntry: ""
        command: ["sh", "-c", "printf '%s' \"$1\" | cliphist decode | wl-copy", "sh", rawEntry]
    }

    Process {
        id: clipDeleteProc
        property string rawEntry: ""
        command: ["sh", "-c", "printf '%s' \"$1\" | cliphist delete", "sh", rawEntry]
        onExited: root.refreshClipboard()
    }

    Process {
        id: clipWipeProc
        command: ["cliphist", "wipe"]
        onExited: root.refreshClipboard()
    }

    function refreshClipboard() {
        clipboardLoading = true
        if (!clipListProc.running) clipListProc.running = true
    }

    function copyClipboardItem(item) {
        if (!item) return
        clipCopyProc.rawEntry = item.raw
        clipCopyProc.running = true
        activeDrawer = ""
    }

    function deleteClipboardItem(item) {
        if (!item) return
        clipDeleteProc.rawEntry = item.raw
        clipDeleteProc.running = true
    }

    function wipeClipboard() {
        clipWipeProc.running = true
    }

    // ───────────────────────── No Idle-Lock (hypridle + systemd-inhibit) ─────────────────────────
    property bool noIdleLock: false

    Process {
        id: idleLockCheckProc
        command: ["sh", "-c", "pgrep -x hypridle >/dev/null 2>&1"]
        onExited: code => {
            // If hypridle isn't running while inhibitProc is running, keep true; otherwise reflect actual state
            if (code !== 0 && !idleInhibitProc.running) {
                root.noIdleLock = true
            }
        }
    }

    Process {
        id: idleInhibitProc
        command: ["systemd-inhibit", "--what=idle", "--who=YoRHa-OS", "--why=No Idle-Lock mode", "sleep", "infinity"]
        running: root.noIdleLock
    }

    Process {
        id: hypridleStopProc
        command: ["sh", "-c", "pkill -x hypridle 2>/dev/null; true"]
    }

    Process {
        id: hypridleStartProc
        command: ["sh", "-c", "pgrep -x hypridle >/dev/null 2>&1 || (command -v hypridle >/dev/null 2>&1 && nohup hypridle >/dev/null 2>&1 &)"]
    }

    function setNoIdleLock(enable) {
        if (root.noIdleLock === enable) return
        root.noIdleLock = enable
        if (enable) {
            hypridleStopProc.running = true
        } else {
            hypridleStartProc.running = true
        }
    }

    function toggleNoIdleLock() {
        setNoIdleLock(!noIdleLock)
    }

    // ───────────────────────── IPC for Hyprland Keybinds ─────────────────────────
    IpcHandler {
        target: "yorha"
        function toggleDrawer(name: string): void {
            root.toggleDrawer(name)
        }
        function togglePower(): void {
            root.togglePowerOverlay()
        }
        function toggleTheme(): void {
            Style.darkMode = !Style.darkMode
        }
        function toggleIdleLock(): void {
            root.toggleNoIdleLock()
        }
        function closeAll(): void {
            root.closeAll()
        }
    }
}
