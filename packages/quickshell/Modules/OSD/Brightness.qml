import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    signal changed(string icon, real level)

    property int maxBrightness: 0
    property int currentBrightness
    // The first reads after startup populate state; only show the OSD for
    // changes after that.
    property bool armed: false

    Timer {
        interval: 2000
        running: true
        onTriggered: armed = true
    }

    onCurrentBrightnessChanged: {
        if (armed && maxBrightness > 0)
            changed("brightness-high-symbolic", currentBrightness / maxBrightness);
    }

    Process {
        running: true
        command: ["brightnessctl", "max"]
        stdout: StdioCollector {
            onStreamFinished: {
                maxBrightness = parseInt(text) || 0
            }
        }
    }

    Process {
        id: getCurrentBrightness
        running: true
        command: ["brightnessctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const value = parseInt(text);
                if (Number.isFinite(value))
                    currentBrightness = value;
            }
        }
    }

    Process {
        running: true
        command: ["udevadm", "monitor", "--subsystem-match=backlight"]
        stdout: SplitParser {
            splitMarker: "UDEV"
            onRead: getCurrentBrightness.running = true
        }
    }
}
