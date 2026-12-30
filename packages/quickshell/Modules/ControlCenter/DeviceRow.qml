import QtQuick
import qs.Common

SettingsRow {
    id: device

    property string description: ""
    property bool expanded: false
    property string action: "select"
    hint: "Enter " + action + (description ? (expanded ? "   h collapse" : "   l details") : "")
    extraHeight: expanded ? 6 + info.implicitHeight : 0
    onActiveFocusChanged: if (!activeFocus) expanded = false
    Keys.onPressed: event => {
        if (description && (event.key === Qt.Key_L || (expanded && event.key === Qt.Key_H))) {
            expanded = event.key === Qt.Key_L;
            event.accepted = true;
        }
    }
    Text {
        id: info
        visible: device.expanded
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        anchors.left: parent.left
        anchors.leftMargin: 10
        width: parent.width - 20
        text: device.description
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: 11
    }
}
