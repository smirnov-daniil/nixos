import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import qs.Common
import qs.Widgets

BarIcon {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property int percent: Math.round(device.percentage * 100)
    readonly property bool charging: device.state === UPowerDeviceState.Charging
        || device.state === UPowerDeviceState.FullyCharged

    visible: device.ready && device.isLaptopBattery

    Layout.fillWidth: true

    glyph: {
        if (charging)
            return "battery-charging";
        if (percent >= 90)
            return "battery-full";
        if (percent >= 50)
            return "battery-good";
        if (percent >= 30)
            return "battery-low";
        if (percent >= 15)
            return "battery-caution";
        return "battery-empty";
    }
    color: {
        if (charging)
            return Theme.success;
        if (percent <= 15)
            return Theme.danger;
        if (percent <= 30)
            return Theme.warning;
        return Theme.foreground;
    }
    label: root.percent + "%"
    // The percentage matters most exactly when the glyph turns red, so it
    // follows the glyph rather than staying in the muted shade.
    labelColor: root.color
}
