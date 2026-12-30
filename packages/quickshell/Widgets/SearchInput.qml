import QtQuick
import qs.Common

TextInput {
    id: field

    property bool normal: false
    signal navigate(int delta)
    signal dismissed()

    function start() {
        normal = false;
        forceActiveFocus();
    }

    readOnly: normal
    rightPadding: mode.width + 10
    Keys.onEscapePressed: {
        if (normal)
            dismissed();
        else
            normal = true;
    }
    Keys.onPressed: event => {
        if (normal && (event.key === Qt.Key_I || event.text === "/")) {
            normal = false;
        } else if (normal || event.modifiers === Qt.ControlModifier) {
            switch (event.key) {
            case Qt.Key_J: navigate(1); break;
            case Qt.Key_K: navigate(-1); break;
            case Qt.Key_H: cursorPosition = Math.max(0, cursorPosition - 1); break;
            case Qt.Key_L: cursorPosition = Math.min(length, cursorPosition + 1); break;
            default: return;
            }
        } else {
            return;
        }
        event.accepted = true;
    }

    Text {
        id: mode
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: field.normal ? "j/k select   i edit   Esc close" : "Ctrl+j/k   Esc normal"
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: field.normal ? Theme.success : Theme.muted
    }
}
