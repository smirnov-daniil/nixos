import QtQuick
import Quickshell
import qs.Common
import qs.Widgets

PopupPanel {
    id: root

    property var entries: []
    property int selected: 0

    alignment: "center"
    panelWidth: 314
    panelHeight: 28 + entries.length * 38
    exclusiveKeyboard: true

    function launch(index) {
        const entry = entries[index];
        if (!entry)
            return;
        close();
        Qt.callLater(() => Quickshell.execDetached([entry.cmd]));
    }

    onShownChanged: {
        selected = 0;
        if (shown)
            Qt.callLater(() => rows.forceActiveFocus());
    }

    Column {
        id: rows
        anchors.fill: parent

        Keys.onPressed: event => {
            const count = root.entries.length;
            if (event.isAutoRepeat || !count)
                return;
            if (event.key === Qt.Key_Up || event.key === Qt.Key_Down)
                root.selected = (root.selected + (event.key === Qt.Key_Up ? -1 : 1) + count) % count;
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                root.launch(root.selected);
            else if (event.key === Qt.Key_Escape)
                root.close();
            else {
                const key = event.text.toLowerCase();
                const i = root.entries.findIndex(entry => entry.key === key || entry.ru === key);
                if (i < 0)
                    return;
                root.launch(i);
            }
            event.accepted = true;
        }

        Repeater {
            model: root.entries
            delegate: Rectangle {
                id: row
                required property int index
                required property var modelData
                width: rows.width
                height: 38
                radius: 6
                color: index === root.selected ? Theme.highlight : "transparent"

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 12
                    text: row.modelData.key.toUpperCase() + " / " + row.modelData.ru.toUpperCase()
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.bold: true
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 86
                    text: row.modelData.desc
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: root.selected = row.index
                    onClicked: root.launch(row.index)
                }
            }
        }
    }
}
