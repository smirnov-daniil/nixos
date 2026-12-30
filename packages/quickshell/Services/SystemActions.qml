pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    FileView {
        id: actionsFile
        path: Quickshell.env("QS_FLAKE_ACTIONS_FILE")
        blockLoading: true
    }

    readonly property var actions: JSON.parse(actionsFile.text() || "{}")
    property bool idleInhibited: false
    onIdleInhibitedChanged: {
        if (!idleInhibited)
            awakeTimer.stop();
    }

    readonly property bool timedAwake: awakeTimer.running
    property double awakeUntil: 0

    function setAwake(enabled, minutes) {
        awakeTimer.stop();
        idleInhibited = enabled;
        if (enabled && minutes > 0) {
            awakeTimer.interval = minutes * 60000;
            awakeUntil = Date.now() + awakeTimer.interval;
            awakeTimer.start();
        }
    }

    function toggleAwakeTimer() {
        setAwake(!idleInhibited, 30);
    }

    Timer {
        id: awakeTimer
        onTriggered: root.idleInhibited = false
    }
    property bool nightLight: false
    property int nightTemperature: 4000
    property bool recording: false

    function setNightTemperature(value) {
        nightTemperature = Math.max(2500, Math.min(6500, Math.round(value)));
        if (nightLight)
            Quickshell.execDetached(["gammastep", "-O", String(nightTemperature)]);
    }

    function screenshotScreen() {
        Quickshell.execDetached(actions.screen);
    }

    function screenshotRegion() {
        Quickshell.execDetached(actions.region);
    }

    function toggleRecording() {
        recording = !recording;
    }

    Process {
        id: nightProc
        command: ["sh", "-c", "gammastep -O \"$1\"; trap 'gammastep -x' EXIT TERM INT; while :; do sleep 3600; done", "sh", String(root.nightTemperature)]
        running: root.nightLight
        onExited: root.nightLight = false
    }

    Process {
        id: recordProc
        command: ["sh", "-c", "mkdir -p \"$HOME/Videos\"; exec wf-recorder -f \"$HOME/Videos/recording-$(date +%Y%m%d-%H%M%S).mp4\""]
        running: root.recording
        onExited: root.recording = false
    }
}
