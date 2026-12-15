import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Common
import qs.Services
import qs.Widgets

Column {
    id: root

    required property int halfWidth
    required property int thirdWidth
    readonly property var battery: UPower.displayDevice
    property int maxBrightness: 1
    property int currentBrightness: 0

    function refreshBrightness() {
        brightnessRead.running = true;
    }

    Process {
        id: brightnessRead
        command: ["sh", "-c", "brightnessctl max; brightnessctl get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.maxBrightness = Math.max(1, parseInt(lines[0]) || 1);
                root.currentBrightness = parseInt(lines[1]) || 0;
            }
        }
    }

    function duration(seconds) {
        if (!Number.isFinite(seconds) || seconds <= 0)
            return "—";
        const minutes = Math.round(seconds / 60);
        return Math.floor(minutes / 60) + "h " + String(minutes % 60).padStart(2, "0") + "m";
    }

    width: parent.width
    spacing: 8

    SliderRow {
        width: parent.width
        glyph: "󰃟"
        fillColor: Theme.warning
        value: root.currentBrightness / root.maxBrightness
        onMoved: value => {
            // Floor at 1% — 0% turns the panel completely off.
            const percent = Math.max(1, Math.round(value * 100));
            root.currentBrightness = Math.round(percent / 100 * root.maxBrightness);
            Quickshell.execDetached(["brightnessctl", "set", percent + "%"]);
        }
    }

    SectionLabel {
        visible: root.battery.ready && root.battery.isLaptopBattery
        text: "POWER"
    }

    Rectangle {
        visible: root.battery.ready && root.battery.isLaptopBattery
        width: parent.width
        height: 54
        radius: 8
        color: Theme.surface

        Row {
            anchors {
                fill: parent
                margins: 9
            }
            spacing: 14

            Text {
                text: Math.round(root.battery.percentage * 100) + "%"
                color: Theme.foreground
                font.pixelSize: 15
                font.family: Theme.fontFamily
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text: root.battery.state === UPowerDeviceState.Charging
                        ? root.duration(root.battery.timeToFull) + " to full"
                        : root.duration(root.battery.timeToEmpty) + " remaining"
                    color: Theme.foreground
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }

                Text {
                    text: (root.battery.healthSupported ? Math.round(root.battery.healthPercentage * 100) + "% health · " : "")
                        + root.battery.changeRate.toFixed(1) + " W"
                    color: Theme.muted
                    font.pixelSize: 9
                    font.family: Theme.fontFamily
                }
            }
        }
    }

    // A three-way choice, so its own row of equal thirds rather
    // than sharing the toggles' two-column grid.
    Grid {
        width: parent.width
        columns: 3
        spacing: 6

        Repeater {
            model: [
                {label: "Saver", glyph: "󰌪", value: PowerProfile.PowerSaver},
                {label: "Balanced", glyph: "󰾅", value: PowerProfile.Balanced},
                {label: "Performance", glyph: "󰓅", value: PowerProfile.Performance, hidden: !PowerProfiles.hasPerformanceProfile}
            ]

            MiniButton {
                required property var modelData
                visible: !modelData.hidden
                width: root.thirdWidth
                height: 34
                glyph: modelData.glyph
                text: modelData.label
                active: PowerProfiles.profile === modelData.value
                onClicked: PowerProfiles.profile = modelData.value
            }
        }
    }

    SliderRow {
        visible: SystemActions.nightLight
        width: parent.width
        glyph: "󰖨"
        fillColor: Theme.warning
        value: (SystemActions.nightTemperature - 2500) / 4000
        onMoved: value => SystemActions.setNightTemperature(2500 + value * 4000)
    }

    SectionLabel {
        text: "TOGGLES & CAPTURE"
    }

    // Uniform tiles on a two-column grid. The capture actions stay
    // MiniButtons (they click, they don't toggle) but are sized and
    // lettered to match, so the block reads as one field.
    Grid {
        width: parent.width
        columns: 2
        spacing: 8

        ToggleChip {
            width: root.halfWidth
            glyph: "󰅶"
            text: "Keep awake"
            active: SystemActions.idleInhibited
            onToggled: SystemActions.idleInhibited = !SystemActions.idleInhibited
        }

        ToggleChip {
            width: root.halfWidth
            glyph: "󰖔"
            text: "Night light"
            active: SystemActions.nightLight
            onToggled: SystemActions.nightLight = !SystemActions.nightLight
        }

        ToggleChip {
            width: root.halfWidth
            glyph: SystemActions.recording ? "󰑊" : "󰻃"
            text: SystemActions.recording ? "Stop record" : "Record"
            active: SystemActions.recording
            onToggled: SystemActions.toggleRecording()
        }

        MiniButton {
            width: root.halfWidth
            height: 40
            glyphSize: 15
            textSize: 12
            glyph: "󰹑"
            text: "Full screen"
            onClicked: SystemActions.screenshotScreen()
        }

        MiniButton {
            width: root.halfWidth
            height: 40
            glyphSize: 15
            textSize: 12
            glyph: "󰩭"
            text: "Region"
            onClicked: SystemActions.screenshotRegion()
        }
    }
}
