import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Scope {
    signal changed(string icon, real level)
    readonly property bool isMuted: Pipewire.defaultAudioSink?.audio.muted ?? false
    readonly property real value: Pipewire.defaultAudioSink?.audio.volume ?? 0

    PwObjectTracker { objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource, ...Pipewire.nodes.values.filter(n => n.isStream)]; }

    // The sink binds asynchronously after startup, changing value/muted
    // once — don't flash the OSD for that.
    property bool armed: false

    Timer {
        interval: 2000
        running: true
        onTriggered: armed = true
    }

    function update() {
        if (armed && Pipewire.defaultAudioSink?.audio)
            changed(isMuted || value === 0 ? "audio-volume-muted" : "audio-volume-high", isMuted ? 0 : value);
    }

    onIsMutedChanged: update()
    onValueChanged: update()
}
