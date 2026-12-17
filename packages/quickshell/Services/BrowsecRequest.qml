import QtQuick
import Quickshell.Io

Process {
    id: request

    property bool busy: false
    property bool timedOut: false
    signal finished(string output, string error)

    function run(args) {
        if (busy)
            return;
        timedOut = false;
        busy = true;
        exec(["browsec"].concat(args));
    }

    stdout: StdioCollector { id: output }
    stderr: StdioCollector { id: errors }

    property Timer deadline: Timer {
        interval: 15000
        running: request.running && request.processId > 0
        onTriggered: {
            request.timedOut = true;
            request.signal(9);
        }
    }

    onExited: (code, status) => {
        busy = false;
        const failed = code !== 0 || status !== 0;
        finished(output.text, timedOut ? "Browsec timed out" : failed ? errors.text.trim() || "Browsec command failed" : "");
    }

    onRunningChanged: {
        if (!running && busy) {
            busy = false;
            finished("", "Could not start browsec");
        }
    }
}
