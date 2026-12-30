import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.Widgets

// Fullscreen session menu: lock / logout / suspend / hibernate / poweroff /
// reboot. Click a tile or press its key.
PanelWindow {
    id: root

    required property var lockScreen

    property bool shown: false
    property int selected: 0
    onShownChanged: selected = 0

    readonly property var actions: [
        {key: "a", label: "Lock", glyph: "system-lock-screen", lock: true},
        {key: "e", label: "Logout", glyph: "system-log-out", command: ["loginctl", "terminate-session", Quickshell.env("XDG_SESSION_ID") || "self"]},
        {key: "u", label: "Suspend", glyph: "system-suspend", lock: true, sleep: "suspend"},
        {key: "b", label: "Hibernate", glyph: "system-hibernate", lock: true, sleep: "hibernate"},
        {key: "s", label: "Shutdown", glyph: "system-shutdown", command: ["systemctl", "poweroff"]},
        {key: "r", label: "Reboot", glyph: "system-reboot", command: ["systemctl", "reboot"]}
    ]

    function toggle() {
        shown = !shown;
    }

    function run(action) {
        shown = false;
        if (action.lock)
            root.lockScreen.lock(action.sleep);
        else if (action.command)
            Quickshell.execDetached(action.command);
    }

    visible: shown
    screen: Compositor.focusedScreen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    contentItem {
        focus: root.shown
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.shown = false;
                return;
            }
            if ([Qt.Key_H, Qt.Key_J, Qt.Key_K, Qt.Key_L].includes(event.key)) {
                const delta = event.key === Qt.Key_H || event.key === Qt.Key_K ? -1 : 1;
                root.selected = (root.selected + delta + root.actions.length) % root.actions.length;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.run(root.actions[root.selected]);
                return;
            }
            const action = root.actions.find(a => a.key === event.text.toLowerCase());
            if (action)
                root.run(action);
        }
    }

    Rectangle {
        color: Theme.background
        opacity: 0.88
        anchors.fill: parent
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.shown = false
    }

    Text {
        anchors.top: grid.bottom
        anchors.topMargin: 16
        anchors.horizontalCenter: parent.horizontalCenter
        text: "h/j/k/l select   Enter confirm   Esc close"
        color: Theme.foreground
        font.pixelSize: 12
        font.family: Theme.fontFamily
    }

    GridLayout {
        id: grid
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.75, 900)
        height: Math.min(parent.height * 0.5, 150)
        rows: 1
        columnSpacing: 10

        Repeater {
            model: root.actions

            Rectangle {
                id: tile

                required property int index
                required property var modelData

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: tile.index === root.selected ? Theme.highlight : "transparent"
                border.width: 1
                border.color: tile.index === root.selected ? Theme.accent : Theme.highlight

                Column {
                    anchors.centerIn: parent
                    spacing: 8

                    ActionIcon {
                        name: tile.modelData.glyph
                        color: Theme.primary
                        size: 36
                        anchors.horizontalCenter: parent.horizontalCenter
                    }

                    Text {
                        text: tile.modelData.label
                        color: Theme.foreground
                        font.pixelSize: 13
                        font.family: Theme.fontFamily
                        font.bold: true
                        anchors.horizontalCenter: parent.horizontalCenter
                    }

                    Text {
                        text: "[" + tile.modelData.key + "]"
                        color: Theme.muted
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                }

                MouseArea {
                    id: tileArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: root.selected = tile.index
                    onClicked: root.run(tile.modelData)
                }
            }
        }
    }
}
