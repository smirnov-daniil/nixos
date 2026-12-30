pragma Singleton
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    readonly property var links: [...Pipewire.links.values]
    readonly property var active: links.filter(link => link.state === PwLinkState.Active && link.source && link.target)
    readonly property bool audio: active.some(link => link.source.type === PwNodeType.AudioSource && link.target.isStream)
    readonly property bool video: active.some(link => link.source.type === PwNodeType.VideoSource)
    readonly property string description: [audio ? "Audio input" : "", video ? "Video input" : ""].filter(Boolean).join(" + ")

    PwObjectTracker {
        objects: links
    }
}
