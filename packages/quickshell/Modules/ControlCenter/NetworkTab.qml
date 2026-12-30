import QtQuick
import qs.Common
import qs.Services

Column {
    id: root

    required property var adapter
    property string pendingSsid: ""
    signal openRouting()

    function clearPrompt() {
        pendingSsid = "";
        wifiPassword.text = "";
    }

    function requestPassword(ssid) {
        pendingSsid = ssid;
        wifiPassword.text = "";
        Qt.callLater(() => wifiPassword.forceActiveFocus());
    }

    width: parent.width
    spacing: 8

    SettingsRow {
        heading: true
        enabled: false
        label: "Network"
        glyph: "network-wireless"
    }

    SwitchRow {
        glyph: "network-flightmode-on"
        label: "Airplane mode"
        selected: !Network.networkingEnabled
        onActivated: {
            root.clearPrompt();
            Network.toggleNetworking();
            if (root.adapter && !Network.networkingEnabled)
                root.adapter.enabled = false;
        }
    }

    SwitchRow {
        glyph: "network-wireless"
        label: "Wi-Fi"
        enabled: Network.networkingEnabled
        selected: Network.wifiEnabled
        onActivated: {
            root.clearPrompt();
            Network.toggleWifi();
            if (Network.wifiEnabled)
                Network.scan();
        }
    }

    SectionLabel {
        visible: Network.ethernetConnected
        text: "✓ Ethernet connected"
    }

    SettingsRow {
        visible: Network.wifiEnabled
        enabled: !Network.scanning && !Network.connecting
        label: Network.scanning ? "Scanning…" : Network.connecting ? "Connecting…" : "Scan for networks"
        detail: "r"
        hint: "Enter rescan"
        onActivated: Network.scan()
    }

    Repeater {
        model: ["Connected", "Saved", "Available"]
        Column {
            id: group
            required property string modelData
            required property int index
            width: parent.width
            spacing: 4
            visible: Network.wifiEnabled && networks.count > 0

            SectionLabel { text: group.modelData }

            Repeater {
                id: networks
                model: Network.networks.filter(n => (n.ssid === Network.ssid ? 0 : n.known ? 1 : 2) === group.index)
                DeviceRow {
                    required property var modelData
                    enabled: !Network.connecting && !Network.changing
                    selected: group.index === 0
                    label: modelData.ssid
                    detail: (selected ? "✓ " : "") + modelData.signal + "%"
                    description: label + " · " + (modelData.secured ? "Secured" : "Open") + (modelData.known ? " · Saved" : "")
                    action: selected ? "disconnect" : "connect"
                    onActivated: {
                        root.clearPrompt();
                        if (selected)
                            Network.disconnectWifi();
                        else if (modelData.secured && !modelData.known)
                            root.requestPassword(label);
                        else
                            Network.connect(label, "");
                    }
                }
            }
        }
    }

    SectionLabel {
        visible: Network.wifiEnabled && !Network.scanning && !Network.networks.length
        text: "No networks found"
    }

    SectionLabel {
        width: parent.width
        visible: !!root.pendingSsid
        text: "Password · " + root.pendingSsid
    }

    Rectangle {
        visible: root.pendingSsid !== ""
        width: parent.width
        height: 38
        radius: 8
        color: Theme.surface

        TextInput {
            id: wifiPassword
            readonly property string hint: "Enter connect   Esc cancel"
            anchors {
                left: parent.left
                right: connectWifi.left
                top: parent.top
                bottom: parent.bottom
                leftMargin: 10
                rightMargin: 8
            }
            verticalAlignment: TextInput.AlignVCenter
            echoMode: TextInput.Password
            color: Theme.foreground
            font.pixelSize: 12
            font.family: Theme.fontFamily
            Keys.onReturnPressed: connectWifi.clicked()
            Keys.onEnterPressed: connectWifi.clicked()
            Keys.onEscapePressed: root.clearPrompt()
        }

        MiniButton {
            id: connectWifi
            width: 78
            height: 28
            text: Network.connecting ? "…" : "Connect"
            anchors {
                right: parent.right
                rightMargin: 5
                verticalCenter: parent.verticalCenter
            }
            onClicked: {
                Network.connect(root.pendingSsid, wifiPassword.text);
                root.clearPrompt();
            }
        }
    }

    Text {
        visible: Network.lastError !== ""
        width: parent.width
        text: Network.lastError
        textFormat: Text.PlainText
        color: Theme.danger
        font.pixelSize: 12
        font.family: Theme.fontFamily
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    SectionLabel {
        visible: Network.vpnConnections.length > 0 || Browsec.available
        text: "VPN"
    }

    Repeater {
        model: Network.vpnConnections
        SwitchRow {
            required property string modelData
            glyph: "network-vpn"
            label: modelData
            enabled: !Network.changing
            selected: Network.activeVpns.includes(modelData)
            detail: selected ? "Connected" : ""
            onActivated: Network.toggleVpn(modelData)
        }
    }

    // Not a NetworkManager profile (see Services/Browsec.qml), so it
    // sits beside the nmcli-driven entries rather than in their model.
    SwitchRow {
        visible: Browsec.available
        label: "Browsec"
        glyph: "network-vpn"
        selected: Browsec.enabled
        enabled: Browsec.ready
        onActivated: Browsec.toggle()
    }

    SettingsRow {
        visible: Browsec.available
        label: "Routing rules"
        detail: "›"
        hint: "Enter edit rules"
        onActivated: root.openRouting()
    }

    Text {
        visible: Browsec.available
        width: parent.width
        text: Browsec.pending || Browsec.error || Browsec.status
        textFormat: Text.PlainText
        color: Browsec.error && !Browsec.pending ? Theme.danger : Theme.foreground
        font.pixelSize: 12
        font.family: Theme.fontFamily
        maximumLineCount: 2
        wrapMode: Text.Wrap
        elide: Text.ElideRight
    }
}
