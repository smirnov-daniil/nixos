import Quickshell
import QtQuick
import qs.Services

ShellRoot {
    id: root

    readonly property bool missing: Quickshell.env("CLIENT") === "missing"
    property int step: 0

    Component.onCompleted: {
        if (missing)
            Browsec.available = true;
        else
            Browsec.watching = true;
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            if (root.missing) {
                if (!Browsec.available && !Browsec.ready && !Browsec.routing) {
                    console.log("routing unavailable");
                    Qt.quit();
                }
                return;
            }
            if (!Browsec.ready || Browsec.error)
                return;
            if (root.step === 0 && !Browsec.enabled && Browsec.routing.mode === "all") {
                root.step++;
                Browsec.toggle();
            } else if (root.step === 1 && Browsec.enabled && Browsec.status === "Connected · DE") {
                root.step++;
                Browsec.change(["mode", "include"], "Changing mode");
            } else if (root.step === 2 && Browsec.routing.mode === "include" && Browsec.rules[0]?.value === "example.test") {
                root.step++;
                Browsec.toggle();
            } else if (root.step === 3 && !Browsec.enabled && Browsec.routing.state === "disabled") {
                console.log("routing verified");
                Qt.quit();
            }
        }
    }
}
