pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.Services

FocusScope {
    id: root

    readonly property int preferredHeight: !Browsec.routing ? header.implicitHeight + 112
        : page === "home" ? header.implicitHeight + settings.implicitHeight + 130 + Math.min(5, Math.max(1, Browsec.rules.length)) * 52 : 660
    enabled: visible
    property string page: "home"
    property var target: null
    property string route: ""
    property bool confirmRemoval: false
    readonly property bool editing: target?.index >= 0
    readonly property bool unchanged: {
        if (!editing)
            return true;
        const current = Browsec.rules[target.index];
        return !!current && current.kind === target.rule.kind && current.value === target.rule.value
            && current.route === target.rule.route;
    }
    readonly property string title: {
        switch (page) {
        case "default": return "Default route";
        case "target": return "New rule";
        case "route": return editing ? "Edit rule" : "New rule · route";
        case "connections": return "Connections";
        default: return "Browsec VPN";
        }
    }
    signal back()

    function goBack() {
        if (page === "home") {
            back();
        } else if (confirmRemoval) {
            confirmRemoval = false;
        } else {
            page = page === "route" && !editing ? "target" : "home";
        }
    }

    function save() {
        if (page === "default")
            Browsec.change(["default", route], "Setting default…");
        else if (editing && unchanged)
            Browsec.change(["route", "set", String(target.index), "--country", route], "Saving rule…");
        else if (!editing)
            Browsec.change(["route", "add", target.kind, target.value, "--country", route], "Adding rule…");
    }

    Keys.onEscapePressed: goBack()
    onVisibleChanged: {
        if (visible)
            Qt.callLater(() => { if (visible) backButton.forceActiveFocus(); });
        else {
            page = "home";
            target = null;
        }
    }
    onPageChanged: {
        confirmRemoval = false;
        Browsec.writeError = "";
        if (page === "home")
            target = null;
        if (visible)
            backButton.forceActiveFocus();
        if (page === "route" || page === "default")
            Qt.callLater(() => countries.reset());
    }

    Connections {
        target: Browsec
        function onSaved(operation) {
            if (operation === "route" || operation === "default")
                root.page = "home";
        }
    }

    Column {
        id: header
        width: parent.width
        spacing: 8

        Row {
            spacing: 8

            BrowsecButton {
                id: backButton
                width: 76
                text: root.page === "home" ? "‹ Net" : "‹ Back"
                onClicked: root.goBack()
            }

            Text {
                width: root.width - 168
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: root.title
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
            }

            BrowsecButton {
                width: 76
                text: "Refresh"
                enabled: Browsec.available && !Browsec.pending
                onClicked: {
                    Browsec.writeError = "";
                    Browsec.refresh();
                    if (root.page === "connections")
                        feed.refresh();
                }
            }
        }

        Row {
            spacing: 8

            Text {
                width: root.width - 80
                text: Browsec.available ? Browsec.status : "Browsec is not installed"
                textFormat: Text.PlainText
                color: Browsec.pending ? Theme.warning : Browsec.routing?.state === "connected" ? Theme.success : Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            Text {
                width: 72
                text: Browsec.updated
                color: Theme.base04
                horizontalAlignment: Text.AlignRight
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
        }

        Text {
            visible: !!text
            width: parent.width
            text: Browsec.error
            textFormat: Text.PlainText
            color: Theme.danger
            font.family: Theme.fontFamily
            font.pixelSize: 11
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
    }

    Item {
        anchors.fill: parent
        anchors.topMargin: header.height + 12
        visible: !!Browsec.routing

        Column {
            id: settings
            visible: root.page === "home"
            width: parent.width
            spacing: 10

            Row {
                spacing: 8

                BrowsecButton {
                    width: 94
                    text: Browsec.enabled ? "VPN · On" : "VPN · Off"
                    active: Browsec.enabled
                    enabled: Browsec.ready
                    onClicked: Browsec.toggle()
                }

                BrowsecButton {
                    width: 100
                    text: "Reconnect"
                    enabled: Browsec.ready && Browsec.enabled
                    onClicked: Browsec.change(["reconnect"], "Reconnecting…")
                }

                BrowsecButton {
                    width: 122
                    text: "Connections  ›"
                    onClicked: root.page = "connections"
                }
            }

            SectionLabel { text: "ROUTE THROUGH VPN" }

            SegmentedControl {
                options: [
                    {label: "All", value: "all"},
                    {label: "Only listed", value: "include"},
                    {label: "Except list", value: "exclude"}
                ]
                value: Browsec.routing?.mode ?? ""
                enabled: Browsec.ready
                onChosen: option => {
                    if (value !== option)
                        Browsec.change(["mode", option], "Setting mode…");
                }
            }

            BrowsecButton {
                width: parent.width
                text: "Default route  ·  " + Browsec.routeName(Browsec.routing?.default || "best") + "  ›"
                enabled: Browsec.ready
                onClicked: {
                    root.route = Browsec.routing.default;
                    root.page = "default";
                }
            }

            Row {
                spacing: 8

                SectionLabel {
                    width: root.width - 116
                    text: "RULES · " + Browsec.rules.length
                    anchors.verticalCenter: parent.verticalCenter
                }

                BrowsecButton {
                    width: 108
                    text: "+ Add rule"
                    enabled: Browsec.ready
                    onClicked: {
                        targetEditor.reset();
                        root.page = "target";
                    }
                }
            }
        }

        BrowsecList {
            visible: root.page === "home"
            anchors.fill: parent
            anchors.topMargin: settings.height + 8
            emptyText: "No rules yet. Add a domain, app or PID."
            rows: Browsec.rules.map((rule, index) => ({
                text: rule.kind === "pid" ? "PID " + rule.value.split(":")[0] : rule.value,
                detail: (rule.kind === "pid" ? "This instance" : rule.kind.toUpperCase())
                        + "  →  " + Browsec.routeName(rule.route) + "    ·    Edit  ›",
                index, rule
            }))
            onPicked: row => {
                if (!Browsec.ready)
                    return;
                root.target = row;
                root.route = row.rule.route;
                root.page = "route";
            }
        }

        BrowsecTarget {
            id: targetEditor
            anchors.fill: parent
            visible: root.page === "target"
            onChosen: (kind, value, label) => {
                root.target = {kind, value, text: label};
                root.route = "default";
                root.page = "route";
            }
        }

        Item {
            anchors.fill: parent
            visible: root.page === "default" || root.page === "route"

            Column {
                id: options
                width: parent.width
                spacing: 8

                Text {
                    visible: root.page === "route"
                    width: parent.width
                    text: !root.unchanged ? "Rules changed. Go back and select the rule again." : root.target?.text ?? ""
                    textFormat: Text.PlainText
                    color: root.unchanged ? Theme.foreground : Theme.warning
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideMiddle
                }

                Row {
                    spacing: 8
                    Repeater {
                        model: root.page === "default" ? ["best"] : ["default", "best", "direct"]
                        BrowsecButton {
                            required property string modelData
                            width: root.page === "default" ? root.width : (root.width - 16) / 3
                            text: modelData === "best" ? "Best server" : Browsec.routeName(modelData)
                            active: root.route === modelData
                            onClicked: root.route = modelData
                        }
                    }
                }

                SectionLabel { text: "COUNTRY" }
            }

            BrowsecList {
                id: countries
                anchors.fill: parent
                anchors.topMargin: options.height + 8
                anchors.bottomMargin: actions.height + 8
                placeholder: "Find country code…"
                rows: Browsec.countries.map(code => ({text: code.toUpperCase(), value: code}))
                selected: root.route
                onPicked: row => root.route = row.value
            }

            Row {
                id: actions
                anchors.bottom: parent.bottom
                spacing: 8
                enabled: Browsec.ready && root.unchanged

                BrowsecButton {
                    visible: root.editing
                    width: 130
                    text: root.confirmRemoval ? "Confirm delete" : "Delete rule"
                    danger: true
                    onClicked: {
                        if (root.confirmRemoval)
                            Browsec.change(["route", "remove", String(root.target.index)], "Deleting rule…");
                        else
                            root.confirmRemoval = true;
                    }
                }

                BrowsecButton {
                    width: root.editing ? root.width - 138 : root.width
                    text: root.confirmRemoval ? "Cancel" : "Save  ·  " + Browsec.routeName(root.route)
                    active: !root.confirmRemoval
                    onClicked: {
                        if (root.confirmRemoval)
                            root.confirmRemoval = false;
                        else
                            root.save();
                    }
                }
            }
        }

        BrowsecConnections {
            id: feed
            anchors.fill: parent
            visible: root.page === "connections"
        }
    }
}
