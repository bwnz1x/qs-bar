pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    // Compositor detection
    readonly property bool isNiri: Boolean(Quickshell.env("NIRI_SOCKET")) || (Quickshell.env("XDG_CURRENT_DESKTOP") || "").toLowerCase().includes("niri")
    readonly property bool isHyprland: !isNiri && (Boolean(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) || (Quickshell.env("XDG_CURRENT_DESKTOP") || "").toLowerCase().includes("hyprland") || (Hyprland.workspaces?.values?.length ?? 0) > 0)
    readonly property string compositor: isNiri ? "niri" : (isHyprland ? "hyprland" : "unknown")

    signal workspaceChanged(int id)

    // ───────────────────────── Hyprland State ─────────────────────────
    readonly property int hyprFocusedId: Hyprland.focusedWorkspace?.id ?? 1
    readonly property var hyprWsList: {
        let top = 5
        const vals = Hyprland.workspaces?.values ?? []
        for (const w of vals) {
            if (w.id > top && w.id <= 10) top = w.id
        }
        const out = []
        for (let i = 1; i <= top; i++) out.push(i)
        return out
    }

    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            if (root.isHyprland) {
                root.workspaceChanged(root.hyprFocusedId)
            }
        }
    }

    // ───────────────────────── Niri State ─────────────────────────
    property int niriFocusedId: 1
    property var niriWorkspaces: []
    property var niriWsIdToIdx: ({})

    readonly property var niriWsList: {
        let top = Math.max(5, root.niriWorkspaces.length)
        for (let i = 0; i < root.niriWorkspaces.length; i++) {
            const idx = root.niriWorkspaces[i].idx ?? root.niriWorkspaces[i].id
            if (idx > top && idx <= 10) top = idx
        }
        const out = []
        for (let i = 1; i <= Math.min(10, top); i++) out.push(i)
        return out
    }

    function updateNiriWorkspaces(list) {
        if (!Array.isArray(list)) return
        root.niriWorkspaces = list
        const idMap = {}
        let focusedIdx = 1
        for (let i = 0; i < list.length; i++) {
            const w = list[i]
            const idx = w.idx ?? (i + 1)
            idMap[w.id] = idx
            if (w.is_focused) {
                focusedIdx = idx
            } else if (w.is_active && focusedIdx === 1) {
                focusedIdx = idx
            }
        }
        root.niriWsIdToIdx = idMap
        if (focusedIdx !== root.niriFocusedId) {
            root.niriFocusedId = focusedIdx
            root.workspaceChanged(focusedIdx)
        }
    }

    function handleNiriWorkspaceActivated(activated) {
        if (!activated) return
        const targetId = activated.id
        const idx = root.niriWsIdToIdx[targetId] ?? targetId
        if (idx && idx !== root.niriFocusedId) {
            root.niriFocusedId = idx
            root.workspaceChanged(idx)
        }
        if (!niriPoll.running) niriPoll.running = true
    }

    // Continuous event stream for Niri
    Process {
        id: niriStream
        command: ["niri", "msg", "--json", "event-stream"]
        running: root.isNiri
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (!line) return
                try {
                    const ev = JSON.parse(line)
                    if (ev.WorkspacesChanged) {
                        root.updateNiriWorkspaces(ev.WorkspacesChanged.workspaces)
                    } else if (ev.WorkspaceActivated) {
                        root.handleNiriWorkspaceActivated(ev.WorkspaceActivated)
                    } else if (ev.WindowOpenedOrChanged || ev.WindowClosed) {
                        if (!niriPoll.running) niriPoll.running = true
                    }
                } catch (e) {}
            }
        }
        onExited: {
            if (root.isNiri) niriRestartTimer.restart()
        }
    }

    Timer {
        id: niriRestartTimer
        interval: 1000
        onTriggered: {
            if (root.isNiri && !niriStream.running) niriStream.running = true
        }
    }

    // Polling fallback for Niri
    Process {
        id: niriPoll
        command: ["niri", "msg", "--json", "workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text.trim())
                    root.updateNiriWorkspaces(list)
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 3500
        running: root.isNiri
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (root.isNiri && !niriPoll.running) niriPoll.running = true
        }
    }

    // ───────────────────────── Unified Public API ─────────────────────────
    readonly property int focusedWorkspaceId: root.isNiri ? root.niriFocusedId : root.hyprFocusedId
    readonly property var workspaceList: root.isNiri ? root.niriWsList : root.hyprWsList

    function isOccupied(idx) {
        if (root.isNiri) {
            return root.niriWorkspaces.some(w => (w.idx === idx || w.id === idx) && w.active_window_id !== null && w.active_window_id !== undefined)
        }
        return (Hyprland.workspaces?.values ?? []).some(w => w.id === idx && (w.toplevels?.values?.length ?? 1) > 0)
    }

    Process {
        id: dispatchProc
        property var cmd: []
        command: cmd
    }

    function focusWorkspace(idx) {
        if (root.isNiri) {
            dispatchProc.cmd = ["niri", "msg", "action", "focus-workspace", String(idx)]
            dispatchProc.running = true
        } else {
            // Hyprland Lua dispatcher
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + idx + " })")
        }
    }

    function toggleTouchpad(enabled, devName) {
        if (root.isNiri) {
            dispatchProc.cmd = ["niri", "msg", "action", "toggle-touchpad"]
            dispatchProc.running = true
        } else {
            const dev = devName || "ftcs0038:00-2808:0106-touchpad"
            dispatchProc.cmd = ["hyprctl", "repl", "return hl.device({ name = \"" + dev + "\", enabled = " + (enabled ? "true" : "false") + " })"]
            dispatchProc.running = true
        }
    }
}
