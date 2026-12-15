pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    // Compositor detection
    readonly property bool isNiri: Boolean(Quickshell.env("NIRI_SOCKET")) || (Quickshell.env("XDG_CURRENT_DESKTOP") || "").toLowerCase().includes("niri")
    readonly property bool isKde: !isNiri && (
        Boolean(Quickshell.env("KDE_FULL_SESSION")) ||
        (Quickshell.env("XDG_CURRENT_DESKTOP") || "").toLowerCase().includes("kde") ||
        (Quickshell.env("XDG_SESSION_DESKTOP") || "").toLowerCase().includes("plasma") ||
        (Quickshell.env("DESKTOP_SESSION") || "").toLowerCase().includes("plasma")
    )
    readonly property bool isHyprland: !isNiri && !isKde && (
        Boolean(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) ||
        (Quickshell.env("XDG_CURRENT_DESKTOP") || "").toLowerCase().includes("hyprland") ||
        (Hyprland.workspaces?.values?.length ?? 0) > 0
    )
    readonly property string compositor: isNiri ? "niri" : (isKde ? "kde" : (isHyprland ? "hyprland" : "unknown"))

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

    // ───────────────────────── KDE Plasma (KWin) State ─────────────────────────
    property int kdeFocusedId: 1
    property int kdeDesktopCount: 4

    readonly property var kdeWsList: {
        const top = Math.max(5, Math.min(10, root.kdeDesktopCount))
        const out = []
        for (let i = 1; i <= top; i++) out.push(i)
        return out
    }

    function updateKdeWorkspaces(focused, count) {
        if (!isNaN(count) && count >= 1) {
            root.kdeDesktopCount = count
        }
        if (!isNaN(focused) && focused >= 1 && focused !== root.kdeFocusedId) {
            root.kdeFocusedId = focused
            root.workspaceChanged(focused)
        }
    }

    // Continuous DBus signal stream for KWin VirtualDesktopManager
    Process {
        id: kdeStream
        command: [
            "dbus-monitor",
            "--session",
            "type='signal',sender='org.kde.KWin',path='/VirtualDesktopManager'"
        ]
        running: root.isKde
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (!line) return
                if (line.includes("currentChanged") || line.includes("countChanged") || line.includes("desktopCreated") || line.includes("desktopRemoved")) {
                    if (!kdePoll.running) kdePoll.running = true
                }
            }
        }
        onExited: {
            if (root.isKde) kdeRestartTimer.restart()
        }
    }

    Timer {
        id: kdeRestartTimer
        interval: 1000
        onTriggered: {
            if (root.isKde && !kdeStream.running) kdeStream.running = true
        }
    }

    // Poll current desktop index (1-based) and total virtual desktop count from KWin DBus
    Process {
        id: kdePoll
        command: [
            "sh", "-c",
            "cur=$(qdbus6 org.kde.KWin /KWin org.kde.KWin.currentDesktop 2>/dev/null); " +
            "[ -z \"$cur\" ] && cur=$(busctl --user call org.kde.KWin /KWin org.kde.KWin currentDesktop 2>/dev/null | awk '{print $2}'); " +
            "cnt=$(qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.count 2>/dev/null); " +
            "[ -z \"$cnt\" ] && cnt=$(busctl --user get-property org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager count 2>/dev/null | awk '{print $2}'); " +
            "echo \"${cur:-1} ${cnt:-4}\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(/\s+/).map(Number)
                if (parts.length >= 2) {
                    root.updateKdeWorkspaces(parts[0], parts[1])
                }
            }
        }
    }

    Timer {
        interval: 2500
        running: root.isKde
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (root.isKde && !kdePoll.running) kdePoll.running = true
        }
    }

    // ───────────────────────── Unified Public API ─────────────────────────
    readonly property int focusedWorkspaceId: root.isNiri ? root.niriFocusedId : (root.isKde ? root.kdeFocusedId : root.hyprFocusedId)
    readonly property var workspaceList: root.isNiri ? root.niriWsList : (root.isKde ? root.kdeWsList : root.hyprWsList)

    function isOccupied(idx) {
        if (root.isNiri) {
            return root.niriWorkspaces.some(w => (w.idx === idx || w.id === idx) && w.active_window_id !== null && w.active_window_id !== undefined)
        }
        if (root.isKde) {
            return idx <= root.kdeDesktopCount
        }
        return (Hyprland.workspaces?.values ?? []).some(w => w.id === idx && (w.toplevels?.values?.length ?? 1) > 0)
    }

    Process {
        id: dispatchProc
        property var cmd: []
        command: cmd
        onExited: {
            if (root.isKde && !kdePoll.running) kdePoll.running = true
        }
    }

    function focusWorkspace(idx) {
        if (root.isNiri) {
            dispatchProc.cmd = ["niri", "msg", "action", "focus-workspace", String(idx)]
            dispatchProc.running = true
        } else if (root.isKde) {
            dispatchProc.cmd = [
                "sh", "-c",
                "target=\"$1\"; " +
                "cnt=$(qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.count 2>/dev/null || echo 1); " +
                "while [ \"$cnt\" -lt \"$target\" ]; do " +
                "  qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.createDesktop \"$cnt\" \"Desktop $((cnt + 1))\" >/dev/null 2>&1 || break; " +
                "  cnt=$((cnt + 1)); " +
                "done; " +
                "qdbus6 org.kde.KWin /KWin org.kde.KWin.setCurrentDesktop \"$target\" >/dev/null 2>&1 || " +
                "busctl --user call org.kde.KWin /KWin org.kde.KWin setCurrentDesktop i \"$target\" >/dev/null 2>&1",
                "sh", String(idx)
            ]
            dispatchProc.running = true
        } else {
            // Hyprland Lua dispatcher
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + idx + " })")
        }
    }
}
