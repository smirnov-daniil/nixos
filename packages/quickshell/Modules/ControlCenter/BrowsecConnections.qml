import QtQuick
import qs.Common
import qs.Services

Item {
    id: root

    property bool paused: false
    property string updated: ""
    property string error: ""
    property var rows: []

    function refresh() {
        request.run(["connections"]);
    }

    onVisibleChanged: {
        if (visible) {
            paused = false;
            refresh();
            Qt.callLater(() => connections.reset());
        } else {
            rows = [];
            updated = "";
            error = "";
        }
    }

    Timer {
        interval: 5000
        running: root.visible && !root.paused
        repeat: true
        onTriggered: root.refresh()
    }

    BrowsecRequest {
        id: request
        onFinished: (output, error) => {
            if (!root.visible)
                return;
            root.error = error;
            if (error)
                return;
            try {
                const next = JSON.parse(output).connections.map(c => ({
                    text: c.host + ":" + c.port,
                    detail: (c.app || "Unknown") + (c.pid ? " · " + c.pid : "") + "  →  "
                        + c.route + (c.country ? " · " + c.country.toUpperCase() : "")
                }));
                if (JSON.stringify(root.rows) !== JSON.stringify(next))
                    root.rows = next;
                root.updated = Qt.formatTime(new Date(), "hh:mm:ss");
            } catch (e) {
                root.error = "Invalid connection list";
            }
        }
    }

    Column {
        id: header
        width: parent.width
        spacing: 8

        Row {
            spacing: 8

            SectionLabel {
                anchors.verticalCenter: parent.verticalCenter
                width: root.width - 100
                text: request.busy ? "LOADING…" : root.rows.length + " CONNECTIONS  ·  " + root.updated
            }

            BrowsecButton {
                width: 92
                text: root.paused ? "Resume" : "Pause"
                onClicked: {
                    root.paused = !root.paused;
                    if (!root.paused)
                        root.refresh();
                }
            }
        }

        Text {
            visible: !!root.error
            width: parent.width
            text: root.error
            textFormat: Text.PlainText
            color: Theme.danger
            font.family: Theme.fontFamily
            font.pixelSize: 11
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
    }

    BrowsecList {
        id: connections
        anchors.fill: parent
        anchors.topMargin: header.height + 8
        selectable: false
        placeholder: "Filter by app, host, PID or route…"
        emptyText: request.busy ? "Loading connections…" : root.rows.length ? "No matches" : "No connections"
        rows: root.rows
    }
}
