import QtQuick
import qs.Common

Rectangle {
    id: button

    required property string text
    property string detail: ""
    property bool active: false
    property bool danger: false
    property bool highlighted: activeFocus
    property bool interactive: true
    signal clicked()

    height: detail ? 44 : 32
    radius: 8
    color: active ? Theme.success : highlighted || mouse.containsMouse ? Theme.highlight : Theme.surface
    opacity: enabled ? 1 : 0.55
    border.color: activeFocus ? Theme.foreground : "transparent"
    activeFocusOnTab: true
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    Column {
        width: parent.width - 16
        anchors.centerIn: parent
        spacing: 2

        Text {
            width: parent.width
            text: button.text
            maximumLineCount: 1
            textFormat: Text.PlainText
            color: button.active ? Theme.background : button.danger ? Theme.danger : Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.bold: button.active
            horizontalAlignment: button.detail ? Text.AlignLeft : Text.AlignHCenter
            elide: Text.ElideMiddle
        }

        Text {
            width: parent.width
            visible: !!button.detail
            text: button.detail
            maximumLineCount: 1
            textFormat: Text.PlainText
            color: button.active ? Theme.background : Theme.base04
            font.family: Theme.fontFamily
            font.pixelSize: 11
            elide: Text.ElideMiddle
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: button.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
