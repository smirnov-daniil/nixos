import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Services
import qs.Widgets
import "../../Services/Workspace.js" as Workspace

// niri workspaces for this bar's output. Empty workspaces are hidden
// unless active or urgent, so the column stays short.
Repeater {
    id: root

    required property string output

    model: Compositor.workspacesOn(output).filter(
        ws => ws.occupied || ws.active_window_id !== null || ws.is_active || ws.is_urgent)

    Item {
        id: entry

        required property var modelData

        Layout.preferredWidth: Theme.barWidth
        Layout.fillWidth: true
        Layout.preferredHeight: Theme.barWidth
        Layout.alignment: Qt.AlignCenter

        // Named workspaces w0..w9 map to keys Mod+1..Mod+0.
        readonly property string label: Workspace.label(modelData).slice(0, 1)
        readonly property var activeWindow: Compositor.windows.find(w => w.id === modelData.active_window_id)
        Accessible.role: Accessible.Button
        Accessible.name: Workspace.label(modelData) + " " + (activeWindow?.title || "")
        Accessible.onPressAction: Compositor.focusWorkspace(modelData)

        Rectangle {
            visible: entry.modelData.is_active || entry.modelData.is_urgent
            width: 3
            height: 22
            radius: 1
            color: entry.modelData.is_urgent ? Theme.danger : Theme.primary
            anchors.verticalCenter: parent.verticalCenter
        }

        AppIcon {
            id: app
            anchors.centerIn: parent
            width: 20
            height: width
            visible: !!entry.activeWindow?.app_id
            appId: entry.activeWindow?.app_id || ""
        }

        Rectangle {
            width: 13
            height: width
            radius: 4
            color: Theme.background
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: app.visible ? 9 : 0
            anchors.verticalCenterOffset: anchors.horizontalCenterOffset

            Text {
                text: entry.label
                color: entry.modelData.is_urgent ? Theme.danger : Theme.foreground
                font.pixelSize: app.visible ? 11 : 13
                font.family: Theme.fontFamily
                font.bold: true
                anchors.centerIn: parent
            }
        }

        Timer {
            id: delay
            interval: 250
            running: mouse.containsMouse && !!entry.activeWindow && !flyout.visible
            onTriggered: flyout.visible = true
        }

        BarFlyout {
            id: flyout
            anchorItem: entry
            anchorHovered: mouse.containsMouse && visible

            Loader {
                active: flyout.visible
                sourceComponent: Column {
                    spacing: 6
                    Text {
                        width: 260
                        text: Workspace.label(entry.modelData) + "   " + (entry.activeWindow?.title || "")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.foreground
                    }
                    WorkspaceMap {
                        width: 260
                        height: 120
                        windows: Compositor.windows.filter(w => w.workspace_id === entry.modelData.id)
                        selected: entry.activeWindow
                        onChosen: window => {
                            flyout.forceClose();
                            Compositor.focusWindow(window);
                        }
                    }
                }
            }
        }

        MouseArea {
            id: mouse
            hoverEnabled: true
            anchors.fill: parent
            onClicked: Compositor.focusWorkspace(entry.modelData)
        }
    }
}
