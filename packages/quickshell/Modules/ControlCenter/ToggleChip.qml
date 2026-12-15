import QtQuick
import qs.Common

Rectangle {
    id: toggleChip

    property string glyph: ""
    property string text: ""
    property bool active: false
    signal toggled

    width: 145
    height: 40
    radius: 10
    color: active ? Theme.accent : Theme.surface

    Row {
        anchors.centerIn: parent
        spacing: 8

        Text {
            text: toggleChip.glyph
            color: toggleChip.active ? Theme.background : Theme.foreground
            font.pixelSize: 15
            font.family: Theme.fontFamily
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
