pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Shared PipeWire audio state: default sink/source, output device switching, mic mute, and live mic/recording indicators.
Singleton {
    id: root

    readonly property PwNode defaultSink: Pipewire.defaultAudioSink
    readonly property PwNode defaultSource: Pipewire.defaultAudioSource

    // Track all audio nodes so volume/mute/stream properties stay live
    readonly property var audioNodes: Pipewire.nodes.values.filter(n => n && n.audio)
    PwObjectTracker {
        objects: root.audioNodes
    }

    // Physical/virtual output sinks (exclude per-app playback streams)
    readonly property var outputSinks: Pipewire.nodes.values.filter(n => n && n.isSink && !n.isStream && n.audio)

    // True when an active PipeWire capture stream (e.g. Discord, OBS, browser call) is reading audio
    readonly property bool micInUse: Pipewire.nodes.values.some(n =>
        n && n.isStream && !n.isSink && n.audio && !n.audio.muted
    )

    readonly property bool micMuted: defaultSource?.audio?.muted ?? false
    readonly property real micVolume: defaultSource?.audio?.volume ?? 0

    // Shared screen recording indicator state (set by ControlIsland, read by Island)
    property bool screenRecording: false

    function sinkDisplayName(node) {
        if (!node) return "No Output"
        return node.nickname || node.description || node.name || "Audio Output"
    }

    Process {
        id: setDefaultSinkProc
        property int nodeId: -1
        command: ["wpctl", "set-default", String(nodeId)]
    }

    function selectOutputSink(node) {
        if (!node) return
        try {
            Pipewire.preferredDefaultAudioSink = node
        } catch (e) {}
        if (node.id !== undefined && node.id >= 0) {
            setDefaultSinkProc.nodeId = node.id
            setDefaultSinkProc.running = true
        }
    }

    function toggleMicMute() {
        if (defaultSource && defaultSource.audio) {
            defaultSource.audio.muted = !defaultSource.audio.muted
        }
    }
}
