import QtQuick
import Quickshell.Bluetooth
import qs.Common

Column {
    id: root

    required property int halfWidth
    required property var adapter
    signal adapterToggled

    width: parent.width
    spacing: 8

    ToggleChip {
        width: root.halfWidth
        glyph: root.adapter?.enabled ? "󰂯" : "󰂲"
        text: root.adapter?.enabled ? "Bluetooth on" : "Bluetooth off"
        active: root.adapter?.enabled ?? false
        onToggled: {
            if (!root.adapter)
                return;
            root.adapter.enabled = !root.adapter.enabled;
            root.adapterToggled();
        }
    }

    SectionLabel {
        visible: root.adapter?.enabled ?? false
        text: root.adapter?.discovering ? "DEVICES · scanning…" : "DEVICES · right-click to forget"
    }

    ListView {
        width: parent.width
        height: 260
        clip: true
        visible: root.adapter?.enabled ?? false
        // ObjectModel directly: valuesChanged fires only on insert/remove,
        // a filtered JS snapshot would go stale on pair/connect changes.
        model: Bluetooth.devices

        delegate: Item {
            id: deviceRow

            required property BluetoothDevice modelData

            readonly property bool relevant: modelData.name !== ""
                && (modelData.connected || modelData.paired || modelData.bonded
                    || (root.adapter?.discovering ?? false))
            readonly property bool busy: modelData.pairing
                || modelData.state === BluetoothDeviceState.Connecting
                || modelData.state === BluetoothDeviceState.Disconnecting

            visible: relevant
            width: parent ? parent.width : 0
            height: relevant ? 26 : 0

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    text: deviceRow.modelData.connected ? "󰂱" : "󰂯"
                    color: deviceRow.modelData.connected ? Theme.primary : Theme.muted
                    font.pixelSize: 13
                    font.family: Theme.fontFamily
                }

                Text {
                    text: deviceRow.modelData.name
                    color: deviceRow.modelData.connected ? Theme.foreground : Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }

                Text {
                    visible: deviceRow.busy || deviceRow.modelData.batteryAvailable
                    text: {
                        if (deviceRow.modelData.pairing)
                            return "pairing…";
                        if (deviceRow.busy)
                            return "…";
                        return Math.round(deviceRow.modelData.battery * 100) + "%";
                    }
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }

                Text {
                    visible: !deviceRow.modelData.paired && !deviceRow.modelData.bonded
                        && !deviceRow.modelData.connected && !deviceRow.busy
                    text: "new"
                    color: Theme.warning
                    font.pixelSize: 9
                    font.family: Theme.fontFamily
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    const device = deviceRow.modelData;
                    if (deviceRow.busy)
                        return;
                    if (mouse.button === Qt.RightButton) {
                        device.forget();
                    } else if (device.connected) {
                        device.disconnect();
                    } else if (device.paired || device.bonded) {
                        device.connect();
                    } else {
                        device.trusted = true;
                        device.pair();
                    }
                }
            }
        }
    }
}
