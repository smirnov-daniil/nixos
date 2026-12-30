import QtQuick
import qs.Common
import qs.Widgets

Rectangle {
    id: toggleChip

    property string glyph: ""
    property string text: ""
    property bool active: false
    signal toggled
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text || glyph
    Accessible.onPressAction: toggleChip.toggled()
    border.width: activeFocus ? 2 : 0
    border.color: Theme.foreground
    Keys.onSpacePressed: toggleChip.toggled()
    Keys.onReturnPressed: toggleChip.toggled()
    Keys.onEnterPressed: toggleChip.toggled()

    width: 145
    height: 40
    radius: 10
    color: active ? Theme.success : Theme.surface

    Row {
        anchors.centerIn: parent
        spacing: 8

        ActionIcon {
            name: toggleChip.glyph
            color: toggleChip.active ? Theme.background : Theme.foreground
            size: 15
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: toggleChip.text
            color: toggleChip.active ? Theme.background : Theme.foreground
            font.pixelSize: 12
            font.family: Theme.fontFamily
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: toggleChip.toggled()
    }
}
