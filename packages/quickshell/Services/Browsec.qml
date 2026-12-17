pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "BrowsecRoutes.js" as Routes

// Browsec sits next to the WireGuard entries in the VPN section, but it is not
// a NetworkManager profile. The Electron app used to own the account and
// the server choice. Headless reports both interception and session state.
Singleton {
    id: root

    // The old panel checked Desktop's interface with ip link and stopped browbox with pkill.
    property bool watching: false
    // The host may not install Browsec at all, so the row only appears
    // when the desktop service is configured and the CLI is on PATH.
    property bool available: false
    property var routing: null
    property var rules: []
    property var countries: []
    property string updated: ""
    property string readError: ""
    property string writeError: ""
    property string pending: ""
    readonly property bool ready: available && routing !== null && !readError && !pending
    readonly property bool enabled: routing?.enabled ?? false
    readonly property string error: readError || writeError || routing?.error || ""
    readonly property string status: {
        if (pending)
            return pending;
        if (readError)
            return "Status unavailable";
        if (!routing)
            return "Checking Browsec…";
        const state = routing.state.replace(/-/g, " ");
        const country = routing.country ? " · " + routing.country.toUpperCase() : "";
        const latency = routing.latency_ms == null ? "" : " · " + routing.latency_ms + " ms";
        return state[0].toUpperCase() + state.slice(1) + country + latency;
    }
    signal saved(string operation)

    function refresh() {
        if (available && !writer.busy)
            reader.run(["routing"]);
    }

    function change(args, message) {
        if (!ready)
            return;
        writeError = "";
        pending = message;
        reader.obsolete = reader.busy;
        writer.run(args);
    }

    function toggle() {
        change([enabled ? "disable" : "enable"], enabled ? "Disabling…" : "Enabling…");
    }

    function routeName(route) {
        switch (route) {
        case "default": return "Default";
        case "best": return "Best";
        case "direct": return "Direct";
        default: return route.toUpperCase();
        }
    }

    onWatchingChanged: {
        if (watching)
            refresh();
    }

    Process {
        running: true
        // A missing installation exits non-zero with empty stdout.
        command: ["sh", "-c", "test -f /etc/browsec-desktop.json && command -v browsec >/dev/null"]
        onExited: code => {
            root.available = code === 0;
            if (root.watching)
                root.refresh();
        }
    }

    BrowsecRequest {
        id: reader
        property bool obsolete: false

        onFinished: (output, error) => {
            if (obsolete) {
                obsolete = false;
                root.refresh();
                return;
            }
            root.pending = "";
            root.readError = error;
            if (error)
                return;
            try {
                const next = JSON.parse(output);
                if (!Routes.validRouting(next))
                    throw new Error();
                if (JSON.stringify(root.rules) !== JSON.stringify(next.rules))
                    root.rules = next.rules;
                if (JSON.stringify(root.countries) !== JSON.stringify(next.countries))
                    root.countries = next.countries;
                root.routing = next;
                root.updated = Qt.formatTime(new Date(), "hh:mm:ss");
            } catch (e) {
                root.readError = "Invalid response from browsec routing";
            }
        }
    }

    BrowsecRequest {
        id: writer
        onFinished: (output, error) => {
            root.writeError = error;
            if (!error)
                root.saved(command[1]);
            root.refresh();
        }
    }

    Timer {
        interval: root.routing?.state === "connecting" ? 1500 : 5000
        running: root.available && root.watching
        repeat: true
        onTriggered: root.refresh()
    }
}
