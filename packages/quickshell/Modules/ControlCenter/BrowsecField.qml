import QtQuick
import qs.Common

Rectangle {
    id: field

    required property string placeholder
    property alias text: input.text
    readonly property alias editing: input.activeFocus
    signal accepted()
    signal move(int delta)

    function edit() {
        input.forceActiveFocus();
    }

    height: 34
    radius: 8
    color: Theme.surface
    border.color: input.activeFocus ? Theme.primary : Theme.highlight

    Text {
        anchors.fill: input
        text: field.placeholder
        visible: !input.text
        verticalAlignment: Text.AlignVCenter
        color: Theme.base04
        font: input.font
        elide: Text.ElideRight
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.foreground
        font.family: Theme.fontFamily
        font.pixelSize: 12
        clip: true
        selectByMouse: true
        onAccepted: field.accepted()
        Keys.onUpPressed: field.move(-1)
        Keys.onDownPressed: field.move(1)
    }
}
