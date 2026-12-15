pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

Singleton {
    id: root

    // List of notification objects: { id, appName, appIcon, image, summary, body, time: Date, rawNotif }
    property var history: []
    property var currentBanner: null
    property bool isBannerActive: false
    property int bannerStage: 0 // 0: "New Notification", 1: summary + body scrolling
    property bool dndEnabled: false

    property double lastServerNotifMs: 0
    property string lastServerSummary: ""

    function resolveIcon(icon) {
        if (!icon) return ""
        if (icon.startsWith("/") || icon.startsWith("file://") || icon.startsWith("image://")) return icon
        try {
            return Quickshell.iconPath(icon, true) || ""
        } catch (e) {
            return ""
        }
    }

    // Grouping helper
    function getGroupedNotifications() {
        const now = new Date()
        const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
        const yesterdayStart = todayStart - (24 * 60 * 60 * 1000)
        const fiveMinAgo = now.getTime() - (5 * 60 * 1000)

        const sections = [
            { title: "Now", items: [] },
            { title: "Today", items: [] },
            { title: "Yesterday", items: [] },
            { title: "Older", items: [] }
        ]

        for (let i = 0; i < history.length; i++) {
            const item = history[i]
            const t = item.time.getTime()
            if (t >= fiveMinAgo) {
                sections[0].items.push(item)
            } else if (t >= todayStart) {
                sections[1].items.push(item)
            } else if (t >= yesterdayStart) {
                sections[2].items.push(item)
            } else {
                sections[3].items.push(item)
            }
        }

        // For each section, group by appName
        const result = []
        for (let s = 0; s < sections.length; s++) {
            const sec = sections[s]
            if (sec.items.length === 0) continue

            const appMap = {}
            for (let j = 0; j < sec.items.length; j++) {
                const notif = sec.items[j]
                const app = notif.appName || "Notification"
                if (!appMap[app]) {
                    appMap[app] = { appName: app, appIcon: notif.image || notif.appIcon, list: [] }
                }
                appMap[app].list.push(notif)
            }
            result.push({ sectionTitle: sec.title, appGroups: Object.values(appMap) })
        }
        return result
    }

    function removeNotification(id) {
        history = history.filter(item => item.id !== id)
    }

    function dismissNotification(item) {
        if (!item) return
        try {
            if (item.rawNotif && typeof item.rawNotif.dismiss === "function") {
                item.rawNotif.dismiss()
            }
        } catch (e) {}
        removeNotification(item.id)
    }

    function clearAll() {
        history = []
    }

    function triggerAction(item) {
        if (!item || !item.rawNotif) return
        try {
            if (item.rawNotif.actions && item.rawNotif.actions.length > 0) {
                const def = item.rawNotif.actions.find(a => a.identifier === "default") || item.rawNotif.actions[0]
                if (def && typeof def.invoke === "function") {
                    def.invoke()
                }
            } else if (typeof item.rawNotif.dismiss === "function") {
                item.rawNotif.dismiss()
            }
        } catch (e) {
            console.log("Error invoking notification action:", e)
        }
        removeNotification(item.id)
    }

    function pushEntry(entry) {
        // Prepend to history
        root.history = [entry].concat(root.history.slice(0, 49))

        // Trigger Banner display unless Do Not Disturb (DND) is enabled
        if (!root.dndEnabled) {
            root.currentBanner = entry
            root.bannerStage = 0
            root.isBannerActive = true

            stageTimer.restart()
            bannerDurationTimer.restart()
        }
    }

    NotificationServer {
        id: server
        actionsSupported: true
        imageSupported: true
        bodySupported: true
        persistenceSupported: true

        onNotification: notif => {
            notif.tracked = true
            root.lastServerNotifMs = Date.now()
            root.lastServerSummary = notif.summary || ""

            const entry = {
                id: notif.id || Date.now(),
                appName: notif.appName || "System",
                appIcon: root.resolveIcon(notif.appIcon),
                image: root.resolveIcon(notif.image),
                summary: notif.summary || "",
                body: notif.body || "",
                time: new Date(),
                rawNotif: notif
            }

            root.pushEntry(entry)
        }
    }

    // On KDE Plasma, plasmashell usually holds org.freedesktop.Notifications.
    // 1. kde-inhibit --notifications suppresses duplicate corner popups from plasmashell while qs-bar is running.
    // 2. kdeNotifStream captures org.freedesktop.Notifications.Notify calls on DBus so Dynamic Island banners work seamlessly.
    Process {
        id: kdeInhibitProc
        command: ["kde-inhibit", "--notifications", "sleep", "infinity"]
        running: Compositor.isKde
    }

    Process {
        id: kdeNotifStream
        command: [
            "python3", "-u", "-c",
            "import subprocess, re, json\n" +
            "p = subprocess.Popen(['dbus-monitor', '--session', \"type='method_call',interface='org.freedesktop.Notifications',member='Notify'\"], stdout=subprocess.PIPE, text=True)\n" +
            "strings = []\n" +
            "in_notify = False\n" +
            "for line in p.stdout:\n" +
            "    s = line.strip()\n" +
            "    if 'interface=org.freedesktop.Notifications' in s and 'member=Notify' in s:\n" +
            "        in_notify = True\n" +
            "        strings = []\n" +
            "    elif in_notify:\n" +
            "        m = re.match(r'^string \"(.*)\"$', s)\n" +
            "        if m and len(strings) < 4:\n" +
            "            strings.append(m.group(1))\n" +
            "            if len(strings) == 4:\n" +
            "                print(json.dumps({'appName': strings[0] or 'System', 'appIcon': strings[1] or '', 'summary': strings[2] or '', 'body': strings[3] or ''}), flush=True)\n" +
            "                in_notify = False\n"
        ]
        running: Compositor.isKde
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (!line) return
                try {
                    const obj = JSON.parse(line)
                    // Skip if NotificationServer already handled this exact notification
                    if (Date.now() - root.lastServerNotifMs < 400 && obj.summary === root.lastServerSummary) {
                        return
                    }
                    const entry = {
                        id: Date.now() + Math.floor(Math.random() * 1000),
                        appName: obj.appName || "System",
                        appIcon: root.resolveIcon(obj.appIcon),
                        image: "",
                        summary: obj.summary || "",
                        body: obj.body || "",
                        time: new Date(),
                        rawNotif: null
                    }
                    root.pushEntry(entry)
                } catch (e) {}
            }
        }
    }

    // Timer for switching between Stage 0 ("New Notification") and Stage 1 (Summary + Body)
    Timer {
        id: stageTimer
        interval: 1800
        onTriggered: {
            root.bannerStage = 1
        }
    }

    // Total duration before banner automatically collapses back to idle
    Timer {
        id: bannerDurationTimer
        interval: 5000
        onTriggered: {
            root.isBannerActive = false
            root.currentBanner = null
        }
    }
}
