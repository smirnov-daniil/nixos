import QtQuick
import Quickshell.Services.Pipewire
import qs.Common
import qs.Services
import qs.Widgets

Column {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var audioInputs: [...Pipewire.nodes.values].filter(node => !node.isSink && !node.isStream && node.audio !== null)
    readonly property var audioStreams: [...Pipewire.nodes.values].filter(node => node.isStream && node.audio !== null)

    component MediaButton: ActionIcon {
        signal pressed()
        size: 18
        activeFocusOnTab: true
        opacity: enabled ? 1 : 0.45
        Keys.onReturnPressed: pressed()
        Keys.onEnterPressed: pressed()
        Keys.onSpacePressed: pressed()
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            visible: parent.activeFocus
            color: "transparent"
            border.color: Theme.foreground
            radius: 5
        }
        MouseArea {
            anchors.fill: parent
            anchors.margins: -5
            onClicked: parent.pressed()
        }
    }

    PwObjectTracker {
        objects: [...Pipewire.nodes.values]
    }

    width: parent.width
    spacing: 8

    SettingsRow {
        heading: true
        enabled: false
        label: "Audio"
        glyph: "audio-volume-high"
    }

    SectionLabel {
        visible: Capture.description !== ""
        text: Capture.description + " active"
    }

    SectionLabel {
        visible: Media.available
        text: "Now playing"
    }

    Rectangle {
        visible: Media.available
        width: parent.width
        height: 118
        radius: 10
        color: "transparent"

        Image {
            id: albumArt
            width: 76
            height: 76
            anchors {
                left: parent.left
                leftMargin: 10
                top: parent.top
                topMargin: 10
            }
            source: Media.activePlayer?.trackArtUrl ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        Column {
            anchors {
                left: albumArt.right
                leftMargin: 10
                right: parent.right
                rightMargin: 10
                top: parent.top
                topMargin: 10
            }
            spacing: 2

            Text {
                width: parent.width
                text: Media.activePlayer?.trackTitle || Media.activePlayer?.identity || "Unknown track"
                color: Theme.foreground
                font.pixelSize: 12
                font.family: Theme.fontFamily
                font.bold: true
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: Media.activePlayer?.trackArtist || Media.activePlayer?.trackAlbum || ""
                color: Theme.muted
                font.pixelSize: 12
                font.family: Theme.fontFamily
                elide: Text.ElideRight
            }

            Row {
                spacing: 14

                MediaButton {
                    name: "media-skip-backward"
                    enabled: Media.activePlayer?.canGoPrevious ?? false
                    onPressed: Media.activePlayer?.previous()
                }
                MediaButton {
                    name: Media.activePlayer?.isPlaying ? "media-playback-pause" : "media-playback-start"
                    onPressed: Media.activePlayer?.togglePlaying()
                }
                MediaButton {
                    name: "media-skip-forward"
                    enabled: Media.activePlayer?.canGoNext ?? false
                    onPressed: Media.activePlayer?.next()
                }
                MediaButton {
                    visible: Media.activePlayer?.shuffleSupported ?? false
                    name: "media-playlist-shuffle"
                    color: Media.activePlayer?.shuffle ? Theme.success : Theme.muted
                    onPressed: Media.activePlayer.shuffle = !Media.activePlayer.shuffle
                }
            }
        }

        SliderRow {
            width: parent.width - 20
            height: 26
            anchors {
                left: parent.left
                leftMargin: 10
                bottom: parent.bottom
                bottomMargin: 2
            }
            glyph: ""
            value: Media.activePlayer?.length > 0 ? Media.activePlayer.position / Media.activePlayer.length : 0
            onMoved: value => {
                if (Media.activePlayer?.canSeek)
                    Media.activePlayer.position = value * Media.activePlayer.length;
            }
        }
    }

    component Channel: Column {
        id: channel
        required property string title
        required property var node
        required property var nodes
        required property bool output
        signal choose(var device)
        spacing: 4
        width: parent.width

        SectionLabel { text: channel.title }

        SwitchRow {
            enabled: !!channel.node?.audio
            label: channel.output ? "Sound" : "Microphone"
            selected: enabled && !channel.node.audio.muted
            detail: !enabled ? (channel.output ? "No output" : "No input") : selected ? "" : "Muted"
            glyph: channel.output ? (selected ? "audio-volume-high" : "audio-volume-muted")
                : (selected ? "microphone-sensitivity-high" : "microphone-sensitivity-muted")
            onActivated: channel.node.audio.muted = selected
        }

        SliderRow {
            visible: !!channel.node?.audio
            width: parent.width
            glyph: ""
            value: channel.node?.audio.volume ?? 0
            onMoved: value => channel.node.audio.volume = value
        }

        Repeater {
            model: channel.nodes
            DeviceRow {
                required property var modelData
                selected: modelData === channel.node
                label: modelData.description || modelData.name
                detail: selected ? "✓ Default" : ""
                description: modelData.name
                onActivated: channel.choose(modelData)
            }
        }
    }

    Channel {
        title: "Output"
        output: true
        node: root.sink
        nodes: [...Pipewire.nodes.values].filter(n => n.isSink && !n.isStream && n.audio !== null)
        onChoose: device => Pipewire.preferredDefaultAudioSink = device
    }

    Channel {
        title: "Input"
        output: false
        node: root.source
        nodes: root.audioInputs
        onChoose: device => Pipewire.preferredDefaultAudioSource = device
    }

    SectionLabel {
        visible: root.audioStreams.length > 0
        text: "Applications"
    }

    Repeater {
        model: root.audioStreams

        delegate: Item {
            id: streamRow
            required property var modelData

            width: parent ? parent.width : 0
            height: 46

            AppIcon {
                width: 16
                height: width
                appId: streamRow.modelData.properties["application.id"] || streamRow.modelData.properties["application.name"] || ""
                iconName: streamRow.modelData.properties["application.icon-name"] || ""
                fallback: "audio-volume-high"
            }

            Text {
                x: 22
                width: parent.width - x
                text: streamRow.modelData.properties["application.name"] || modelData.properties["media.name"] || modelData.description || modelData.name
                color: Theme.foreground
                font.pixelSize: 12
                font.family: Theme.fontFamily
                elide: Text.ElideRight
            }

            SliderRow {
                width: parent.width
                anchors.bottom: parent.bottom
                glyph: streamRow.modelData.audio.muted ? "audio-volume-muted" : (streamRow.modelData.isSink ? "microphone-sensitivity-high" : "audio-volume-high")
                hint: "h/l volume   Space mute"
                value: streamRow.modelData.audio.volume
                onMoved: value => streamRow.modelData.audio.volume = value
                Keys.onSpacePressed: streamRow.modelData.audio.muted = !streamRow.modelData.audio.muted

                MouseArea {
                    width: 24
                    height: parent.height
                    onClicked: streamRow.modelData.audio.muted = !streamRow.modelData.audio.muted
                }
            }
        }
    }
}
