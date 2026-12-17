import QtQuick
import qs.Common
import qs.Services

Column {
    id: root

    required property int halfWidth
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

    Grid {
        width: parent.width
        columns: 2
        spacing: 8

        ToggleChip {
            width: root.halfWidth
            glyph: Network.statusIcon
            text: Network.wifiEnabled ? (Network.ssid || "Wifi") : "Wifi off"
            active: Network.wifiEnabled
            onToggled: Network.toggleWifi()
        }

        ToggleChip {
            width: root.halfWidth
            glyph: "󰀝"
            text: "Airplane"
            active: !Network.networkingEnabled
            onToggled: {
                Network.toggleNetworking();
                if (root.adapter && !Network.networkingEnabled)
                    root.adapter.enabled = false;
            }
        }
    }

    SectionLabel {
        text: Network.scanning ? "WIFI · scanning…" : "WIFI"
    }

    ListView {
        width: parent.width
        height: 120
        clip: true
        visible: Network.wifiEnabled
        model: Network.networks

        delegate: Item {
            required property var modelData

            width: parent ? parent.width : 0
            height: 26

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    text: modelData.signal >= 75 ? "󰤨" : modelData.signal >= 50 ? "󰤥" : modelData.signal >= 25 ? "󰤢" : "󰤟"
                    color: modelData.inUse ? Theme.success : Theme.foreground
                    font.pixelSize: 13
                    font.family: Theme.fontFamily
                }

                Text {
                    text: modelData.ssid
                    color: modelData.inUse ? Theme.success : Theme.foreground
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                    font.bold: modelData.inUse
                }

                Text {
                    visible: modelData.secured
                    text: "󰌾"
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (modelData.inUse)
                        return;
                    if (modelData.secured && !modelData.known) {
                        root.requestPassword(modelData.ssid);
                    } else {
                        Network.connect(modelData.ssid, "");
                    }
                }
            }
        }
    }

    Rectangle {
        visible: root.pendingSsid !== ""
        width: parent.width
        height: 38
        radius: 8
        color: Theme.surface

        TextInput {
            id: wifiPassword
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
            font.pixelSize: 11
            font.family: Theme.fontFamily
            Keys.onReturnPressed: connectWifi.clicked()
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
        color: Theme.danger
        font.pixelSize: 9
        font.family: Theme.fontFamily
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    SectionLabel {
        visible: Network.vpnConnections.length > 0 || Browsec.available
        text: "VPN"
    }

    Flow {
        visible: Network.vpnConnections.length > 0
        width: parent.width
        spacing: 6

        Repeater {
            model: Network.vpnConnections

            MiniButton {
                required property string modelData
                width: Math.min(150, Math.max(90, vpnName.implicitWidth + 30))
                glyph: "󰦝"
                text: modelData
                active: Network.activeVpns.includes(modelData)
                onClicked: Network.toggleVpn(modelData)

                Text {
                    id: vpnName
                    visible: false
                    text: parent.modelData
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }
            }
        }
    }

    // Not a NetworkManager profile (see Services/Browsec.qml), so it
    // sits beside the nmcli-driven entries rather than in their model.
    Row {
        visible: Browsec.available
        spacing: 8

        BrowsecButton {
            width: root.halfWidth
            text: "󰦝  Browsec" + (Browsec.routing ? (Browsec.enabled ? " · On" : " · Off") : "")
            active: Browsec.enabled
            enabled: Browsec.ready
            onClicked: Browsec.toggle()
        }

        BrowsecButton {
            width: root.halfWidth
            text: "Routing  ›"
            onClicked: root.openRouting()
        }
    }

    Text {
        visible: Browsec.available
        width: parent.width
        text: Browsec.pending || Browsec.error || Browsec.status
        textFormat: Text.PlainText
        color: Browsec.error && !Browsec.pending ? Theme.danger : Theme.foreground
        font.pixelSize: 11
        font.family: Theme.fontFamily
        maximumLineCount: 2
        wrapMode: Text.Wrap
        elide: Text.ElideRight
    }
}
