import QtQuick
import Quickshell.Bluetooth
import qs.Common

Column {
    id: root

    required property var adapter
    signal adapterToggled
    signal discoveryChanged(bool running)

    width: parent.width
    spacing: 8

    SwitchRow {
        heading: true
        label: "Bluetooth"
        glyph: "bluetooth"
        enabled: !!root.adapter
        selected: root.adapter?.enabled ?? false
        onActivated: {
            root.adapter.enabled = !root.adapter.enabled;
            root.adapterToggled();
        }
    }

    function toggleDiscovery() {
        const running = !adapter.discovering;
        adapter.discovering = running;
        discoveryChanged(running);
    }

    Repeater {
        model: ["Connected", "Paired", "Available"]
        Column {
            id: group
            required property int index
            required property string modelData
            width: parent.width
            spacing: 4
            visible: !!root.adapter?.enabled && (index === 2 || devices.matchCount > 0)

            Row {
                width: parent.width
                SectionLabel {
                    text: group.modelData
                    width: parent.width - (scan.visible ? scan.width : 0)
                }
                Text {
                    id: scan
                    visible: group.index === 2
                    text: root.adapter?.discovering ? "Scanning…  r" : "Scan  r"
                    color: pointer.containsMouse ? Theme.foreground : Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    height: 22
                    rightPadding: 12
                    verticalAlignment: Text.AlignVCenter
                    MouseArea {
                        id: pointer
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggleDiscovery()
                    }
                }
            }

            Repeater {
                id: devices
                readonly property int matchCount: [...Bluetooth.devices.values].filter(d =>
                    d.name && (d.connected ? 0 : d.paired || d.bonded ? 1 : 2) === group.index).length
                // ObjectModel directly: valuesChanged fires only on insert/remove,
                // a filtered JS snapshot would go stale on pair/connect changes.
                model: Bluetooth.devices
                DeviceRow {
                    id: deviceRow
                    required property BluetoothDevice modelData
                    readonly property bool paired: modelData.paired || modelData.bonded
                    readonly property bool relevant: !!modelData.name && (modelData.connected ? 0 : paired ? 1 : 2) === group.index
                    readonly property bool busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting
                        || modelData.state === BluetoothDeviceState.Disconnecting
                    property bool confirming: false
                    visible: relevant
                    enabled: !busy
                    destructive: confirming
                    selected: modelData.connected
                    label: modelData.name
                    detail: confirming ? "Forget?" : busy ? (modelData.pairing ? "Pairing…" : "Working…")
                        : activeFocus ? action + "  ↵" : selected && modelData.batteryAvailable
                            ? Math.round(modelData.battery * 100) + "%" : ""
                    description: modelData.address + (modelData.batteryAvailable ? " · " + Math.round(modelData.battery * 100) + "%" : "")
                    action: selected ? "disconnect" : paired ? "connect" : "pair"
                    hint: confirming ? "Enter forget   Esc cancel" : "Enter " + action + (expanded ? "   h hide" : "   l info") + (paired ? "   Del forget" : "")
                    onActiveFocusChanged: if (!activeFocus) confirming = false
                    Keys.onDeletePressed: if (paired) confirming = true
                    Keys.onEscapePressed: event => {
                        event.accepted = confirming;
                        confirming = false;
                    }
                    onActivated: {
                        if (confirming) {
                            confirming = false;
                            modelData.forget();
                        } else if (selected)
                            modelData.disconnect();
                        else if (paired)
                            modelData.connect();
                        else
                            modelData.pair();
                    }
                }
            }
        }
    }
}
