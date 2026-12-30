import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Common
import qs.Services
import qs.Widgets

Column {
    id: root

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

    SectionLabel { text: "DISPLAY" }

    SliderRow {
        width: parent.width
        glyph: "brightness-high-symbolic"
        fillColor: Theme.warning
        value: root.currentBrightness / root.maxBrightness
        onMoved: value => {
            // Floor at 1% — 0% turns the panel completely off.
            const percent = Math.max(1, Math.round(value * 100));
            root.currentBrightness = Math.round(percent / 100 * root.maxBrightness);
            Quickshell.execDetached(["brightnessctl", "set", percent + "%"]);
        }
    }

    SwitchRow {
        label: "Night light"
        glyph: "system-suspend"
        selected: SystemActions.nightLight
        onActivated: SystemActions.nightLight = !selected
    }

    SliderRow {
        visible: SystemActions.nightLight
        width: parent.width
        glyph: "brightness-high-symbolic"
        fillColor: Theme.warning
        value: (SystemActions.nightTemperature - 2500) / 4000
        displayValue: SystemActions.nightTemperature + " K"
        onMoved: value => SystemActions.setNightTemperature(2500 + value * 4000)
    }

    SectionLabel {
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
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }

                Text {
                    text: (root.battery.healthSupported ? Math.round(root.battery.healthPercentage * 100) + "% health · " : "")
                        + root.battery.changeRate.toFixed(1) + " W"
                    color: Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }
            }
        }
    }

    // A three-way choice, so its own row of equal thirds rather
    // than sharing the toggles' two-column grid.
    SegmentedControl {
        options: [
            {label: "Saver", value: PowerProfile.PowerSaver},
            {label: "Balanced", value: PowerProfile.Balanced},
            {label: "Performance", value: PowerProfile.Performance}
        ].slice(0, PowerProfiles.hasPerformanceProfile ? 3 : 2)
        value: PowerProfiles.profile
        onChosen: option => PowerProfiles.profile = option
    }

    SwitchRow {
        label: "Keep awake"
        glyph: "preferences-desktop-screensaver"
        selected: SystemActions.idleInhibited
        detail: SystemActions.timedAwake ? "✓ Timer" : selected ? "✓ On" : "Off"
        onActivated: SystemActions.setAwake(!selected, 0)
    }

    SectionLabel {
        text: "CAPTURE"
    }

    // Uniform tiles on a two-column grid. The capture actions stay
    // MiniButtons (they click, they don't toggle) but are sized and
    // lettered to match, so the block reads as one field.
    SettingsRow {
        glyph: SystemActions.recording ? "media-record" : "camera-video"
        label: SystemActions.recording ? "Stop recording" : "Record screen"
        detail: SystemActions.recording ? "● Recording" : ""
        destructive: SystemActions.recording
        onActivated: SystemActions.toggleRecording()
    }

    Grid {
        width: parent.width
        columns: 2
        spacing: 8

        MiniButton {
            width: (root.width - 8) / 2
            height: 40
            glyphSize: 15
            textSize: 12
            glyph: "camera-photo"
            text: "Full screen"
            onClicked: SystemActions.screenshotScreen()
        }

        MiniButton {
            width: (root.width - 8) / 2
            height: 40
            glyphSize: 15
            textSize: 12
            glyph: "edit-select"
            text: "Region"
            onClicked: SystemActions.screenshotRegion()
        }
    }
}
