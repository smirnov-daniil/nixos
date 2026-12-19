pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "../../Services/BrowsecRoutes.js" as Routes

Item {
    id: root

    property string kind: "domain"
    property bool installed: true
    property var processes: []
    property string processError: ""
    readonly property bool runningList: kind === "pid" || (kind === "app" && !installed)
    readonly property bool fetching: visible && runningList
    readonly property string value: input.text.trim()
    readonly property var applications: visible && kind === "app" && installed
        ? Routes.applications(DesktopEntries.applications.values) : []
    signal chosen(string kind, string value, string label)

    function reset() {
        kind = "domain";
        installed = true;
        input.text = "";
    }

    function focusInput() {
        if (!visible)
            return;
        if (kind !== "domain")
            choices.reset();
        if (kind !== "pid")
            input.edit();
    }

    onKindChanged: {
        input.text = "";
        Qt.callLater(focusInput);
    }
    onInstalledChanged: Qt.callLater(focusInput)
    onVisibleChanged: Qt.callLater(focusInput)
    onFetchingChanged: {
        processes = [];
        if (fetching)
            request.run(["processes"]);
    }

    BrowsecRequest {
        id: request
        onFinished: (output, error) => {
            if (!root.fetching)
                return;
            try {
                root.processes = error ? [] : Routes.processes(JSON.parse(output).processes);
                root.processError = error;
            } catch (e) {
                root.processes = [];
                root.processError = "Invalid process list";
            }
        }
    }

    Column {
        id: header
        width: parent.width
        spacing: 10

        Row {
            spacing: 7
            Repeater {
                model: ["domain", "app", "pid"]
                BrowsecButton {
                    required property string modelData
                    width: (root.width - 14) / 3
                    text: ({domain: "Domain", app: "App", pid: "PID"})[modelData]
                    active: root.kind === modelData
                    onClicked: root.kind = modelData
                }
            }
        }

        SectionLabel {
            text: root.kind === "domain" ? "DOMAIN OR WILDCARD" : root.kind === "app" ? "EXECUTABLE NAME" : "RUNNING PROCESS · THIS INSTANCE ONLY"
        }

        Row {
            visible: root.kind !== "pid"
            spacing: 8

            BrowsecField {
                id: input
                width: root.width - next.width - 8
                placeholder: root.kind === "domain" ? "*.example.com" : "Type a name or pick below"
                onAccepted: {
                    if (next.enabled)
                        next.clicked();
                }
            }

            BrowsecButton {
                id: next
                width: 68
                text: "Next  ›"
                enabled: !!root.value && !root.value.startsWith("-") && !root.value.includes("/")
                onClicked: root.chosen(root.kind, root.value, root.value)
            }
        }

        Row {
            visible: root.kind !== "domain"
            spacing: 8

            BrowsecButton {
                visible: root.kind === "app"
                width: 106
                text: "Installed"
                active: root.installed
                onClicked: root.installed = true
            }

            BrowsecButton {
                visible: root.kind === "app"
                width: 106
                text: "Running"
                active: !root.installed
                onClicked: root.installed = false
            }

            BrowsecButton {
                visible: root.runningList
                width: 104
                text: request.busy ? "Loading…" : "Refresh"
                enabled: !request.busy
                onClicked: request.run(["processes"])
            }
        }
    }

    BrowsecList {
        id: choices
        visible: root.kind !== "domain"
        anchors.fill: parent
        anchors.topMargin: header.height + 8
        placeholder: root.runningList ? "Filter processes by name or PID…" : "Find installed apps…"
        emptyText: root.runningList && request.busy ? "Loading processes…"
            : root.runningList ? root.processError || "No matches" : "No match. For shared launchers, choose PID."
        rows: root.runningList ? root.processes : root.applications
        onPicked: row => {
            if (root.kind === "pid") {
                root.chosen("pid", row.id, row.text + " · " + row.detail);
            } else {
                input.text = row.value;
                input.edit();
            }
        }
    }
}
