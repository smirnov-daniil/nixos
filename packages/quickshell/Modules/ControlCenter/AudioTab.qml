import QtQuick
import Quickshell.Services.Pipewire
import qs.Common
import qs.Services
import qs.Widgets

Column {
    id: root

    required property int halfWidth
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var audioInputs: [...Pipewire.nodes.values].filter(node => !node.isSink && !node.isStream && node.audio !== null)
    readonly property var audioStreams: [...Pipewire.nodes.values].filter(node => node.isStream && node.audio !== null)

    PwObjectTracker {
        objects: [...Pipewire.nodes.values]
    }

    width: parent.width
    spacing: 8

    SliderRow {
        width: parent.width
        glyph: root.sink?.audio.muted ? "󰖁" : "󰕾"
        value: root.sink?.audio.volume ?? 0
        onMoved: value => {
            if (root.sink)
                root.sink.audio.volume = value;
        }
    }

    Grid {
        width: parent.width
        columns: 2
        spacing: 8

        ToggleChip {
            width: root.halfWidth
            glyph: root.sink?.audio.muted ? "󰖁" : "󰕾"
            text: root.sink?.audio.muted ? "Unmute" : "Mute"
            active: !(root.sink?.audio.muted ?? false)
            onToggled: {
                if (root.sink)
                    root.sink.audio.muted = !root.sink.audio.muted;
            }
        }

        ToggleChip {
            width: root.halfWidth
            glyph: root.source?.audio.muted ? "󰍭" : "󰍬"
            text: "Mic"
            active: !(root.source?.audio.muted ?? true)
            onToggled: {
                if (root.source)
                    root.source.audio.muted = !root.source.audio.muted;
            }
        }
    }

    SectionLabel {
        visible: Media.available
        text: "NOW PLAYING"
    }

    Rectangle {
        visible: Media.available
        width: parent.width
        height: 118
        radius: 10
        color: Theme.surface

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
                font.pixelSize: 10
                font.family: Theme.fontFamily
                elide: Text.ElideRight
            }

            Row {
                spacing: 14

                Text {
                    text: "󰒮"
                    color: Media.activePlayer?.canGoPrevious ? Theme.foreground : Theme.muted
                    font.pixelSize: 17
                    font.family: Theme.fontFamily
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        onClicked: Media.activePlayer?.previous()
                    }
                }

                Text {
                    text: Media.activePlayer?.isPlaying ? "󰏤" : "󰐊"
                    color: Theme.accent
                    font.pixelSize: 17
                    font.family: Theme.fontFamily
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        onClicked: Media.activePlayer?.togglePlaying()
                    }
                }

                Text {
                    text: "󰒭"
                    color: Media.activePlayer?.canGoNext ? Theme.foreground : Theme.muted
                    font.pixelSize: 17
                    font.family: Theme.fontFamily
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        onClicked: Media.activePlayer?.next()
                    }
                }

                Text {
                    visible: Media.activePlayer?.shuffleSupported ?? false
                    text: "󰒟"
                    color: Media.activePlayer?.shuffle ? Theme.accent : Theme.muted
                    font.pixelSize: 15
                    font.family: Theme.fontFamily
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        onClicked: Media.activePlayer.shuffle = !Media.activePlayer.shuffle
                    }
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

    SectionLabel {
        text: "OUTPUT"
    }

    ListView {
        width: parent.width
        height: 70
        clip: true
        model: [...Pipewire.nodes.values].filter(n => n.isSink && !n.isStream)

        delegate: Item {
            required property var modelData

            readonly property bool isDefault: modelData === Pipewire.defaultAudioSink

            width: parent ? parent.width : 0
            height: 24

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    text: isDefault ? "󰄬" : " "
                    color: Theme.success
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }

                Text {
                    text: modelData.description || modelData.name
                    color: isDefault ? Theme.foreground : Theme.muted
                    font.pixelSize: 11
                    font.family: Theme.fontFamily
                    elide: Text.ElideRight
                    width: 250
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: Pipewire.preferredDefaultAudioSink = modelData
            }
        }
    }

    SectionLabel {
        visible: root.audioInputs.length > 0
        text: "INPUT"
    }

    ListView {
        width: parent.width
        height: Math.min(root.audioInputs.length * 24, 72)
        clip: true
        visible: root.audioInputs.length > 0
        model: root.audioInputs

        delegate: Item {
            id: inputRow

            required property var modelData
            readonly property bool isDefault: modelData === Pipewire.defaultAudioSource

            width: parent ? parent.width : 0
            height: 24

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    text: inputRow.isDefault ? "󰄬" : " "
                    color: Theme.success
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }

                Text {
                    width: 280
                    text: inputRow.modelData.description || inputRow.modelData.name
                    color: inputRow.isDefault ? Theme.foreground : Theme.muted
                    font.pixelSize: 11
                    font.family: Theme.fontFamily
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: Pipewire.preferredDefaultAudioSource = inputRow.modelData
            }
        }
    }

    SectionLabel {
        visible: root.audioStreams.length > 0
        text: "APPLICATIONS"
    }

    ListView {
        width: parent.width
        height: Math.min(root.audioStreams.length * 48, 144)
        clip: true
        spacing: 2
        visible: root.audioStreams.length > 0
        model: root.audioStreams

        delegate: Item {
            id: streamRow
            required property var modelData

            width: parent ? parent.width : 0
            height: 46

            Text {
                width: parent.width
                text: modelData.properties["application.name"] || modelData.properties["media.name"] || modelData.description || modelData.name
                color: Theme.foreground
                font.pixelSize: 10
                font.family: Theme.fontFamily
                elide: Text.ElideRight
            }

            SliderRow {
                width: parent.width
                anchors.bottom: parent.bottom
                glyph: streamRow.modelData.audio.muted ? "󰖁" : (streamRow.modelData.isSink ? "󰍬" : "󰕾")
                value: streamRow.modelData.audio.volume
                onMoved: value => streamRow.modelData.audio.volume = value

                MouseArea {
                    width: 24
                    height: parent.height
                    onClicked: streamRow.modelData.audio.muted = !streamRow.modelData.audio.muted
                }
            }
        }
    }
}
