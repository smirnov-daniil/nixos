import QtQuick
import qs.Common
import "../Services/Workspace.js" as Workspace

Item {
    id: root

    required property var windows
    required property var selected
    signal chosen(var window)

    Repeater {
        model: Workspace.arrange(root.windows)

        Rectangle {
            id: tile
            required property var modelData
            readonly property var window: modelData.window
            readonly property bool current: window.id === root.selected?.id
            x: modelData.x * root.width + 1
            y: modelData.y * root.height + 1
            width: Math.max(0, modelData.width * root.width - 2)
            height: Math.max(0, modelData.height * root.height - 2)
            z: current ? 2 : window.is_floating ? 1 : 0
            radius: Math.min(7, width / 2, height / 2)
            color: current ? Theme.highlight : Theme.surface
            border.width: current ? 2 : 1
            border.color: current ? Theme.accent : Theme.muted

            AppIcon {
                anchors.centerIn: parent
                width: Math.max(0, Math.min(28, parent.width - 6, parent.height - 6))
                height: width
                visible: width >= 10
                appId: tile.window.app_id || ""
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.chosen(tile.window)
            }
        }
    }
}
